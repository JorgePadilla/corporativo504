# Suscripción de una empresa al SaaS (docs/DECISIONES.md, 7 de diciembre de 2026): control manual. Jorge registra los
# pagos (PagoSuscripcion) y pagado_hasta avanza. Dato de la plataforma: no lleva acts_as_tenant; solo la consola
# plataforma la edita. Mensualidad en centavos de USD; la implementación pactada y sus abonos (PagoImplementacion),
# en centavos de lempiras. Las monedas no se mezclan.
class Suscripcion < ApplicationRecord
  CICLOS = [ 1, 12 ].freeze
  # sin_control no es un valor de la tabla: es la empresa que todavía no tiene suscripción (Suscripcion.estado_de).
  ESTADOS = %i[prueba activa por_vencer vencida suspendida sin_control].freeze
  AVISO_DIAS = 7  # por_vencer: faltan 7 días o menos
  GRACIA_DIAS = 5 # vencida hace 5 días o menos: en gracia (antes del 13 de diciembre solo es una etiqueta)

  include Suscripcion::Implementacion # frente plataforma-implementacion: registrar_abono!

  belongs_to :empresa
  has_many :pagos, -> { order(pagado_el: :desc, id: :desc) }, class_name: "PagoSuscripcion", dependent: :restrict_with_error
  has_many :pagos_implementacion, -> { order(pagado_el: :desc, id: :desc) }, class_name: "PagoImplementacion",
                                                                              dependent: :restrict_with_error

  valida_booleano :suspendida_manual
  validates :empresa_id, uniqueness: true
  validates :monto_mensual_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :ciclo_meses, inclusion: { in: CICLOS }
  validates :implementacion_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :con_alguna_fecha

  # Estado de la empresa en la consola, con la fecha de Honduras (config.time_zone). Nada se bloquea todavía.
  def self.estado_de(suscripcion, hoy: Date.current) = suscripcion ? suscripcion.estado(hoy: hoy) : :sin_control

  def estado(hoy: Date.current)
    return :suspendida if suspendida_manual
    return :vencida if dias_para_vencer(hoy: hoy).negative?
    return :prueba if pagado_hasta.nil?
    dias_para_vencer(hoy: hoy) <= AVISO_DIAS ? :por_vencer : :activa
  end

  # Hasta cuándo puede usar el sistema: lo pagado o, si nunca ha pagado, la prueba.
  def vence_el = pagado_hasta || prueba_hasta
  def dias_para_vencer(hoy: Date.current) = (vence_el - hoy).to_i
  def en_gracia?(hoy: Date.current) = estado(hoy: hoy) == :vencida && dias_para_vencer(hoy: hoy) >= -GRACIA_DIAS

  # --- Pagos de la suscripción (frente plataforma-suscripciones) ---------------------------------------------------
  #
  #   token = suscripcion.token_pago   # va oculto en el formulario "Registrar pago" (uno por carga de la página)
  #   pago = suscripcion.registrar_pago!(monto_centavos: 2_500, meses: 1, metodo: "transferencia", referencia: "TR-881",
  #                                      nota: nil, pagado_el: Date.current, usuario: Current.usuario, token: token)
  #   pago.previously_new_record?      # => false si era un doble envío: devuelve el pago ya registrado, no otro
  #
  # pagado_hasta avanza `meses` meses desde el mayor entre hoy y el vencimiento actual (vence_el): si ya venció, cuenta
  # desde hoy; si no, desde lo que ya tenía pagado (o el fin de la prueba).
  #
  # Doble envío sin columna de token (como `serie_vista` en Ventas::Cobrar): el token firmado dice qué suscripción y cuál
  # era su último pago (id) cuando se cargó el formulario. Dentro de la transacción (BEGIN IMMEDIATE en SQLite: los
  # pagos se registran uno tras otro), si hay pagos más nuevos que ese y uno es el mismo (monto, meses, método,
  # referencia y fecha) se devuelve ese sin mover la fecha; si ninguno es el mismo (otra pestaña registró otro pago),
  # se rechaza para que la persona revise el historial. Un token que falta, está alterado o es de otra suscripción
  # también se rechaza. Todo rechazo llega como PagoRechazado, con el mensaje para la persona.
  class PagoRechazado < StandardError; end

  MAXIMO_USD_CENTAVOS = 10_000_000 # US$ 100,000.00: más es un error de dedo

  # Dólares escritos en un formulario ("25", "1,250.50", "US$ 75.95") → centavos INTEGER con Dinero.parse, sin Float.
  # Vacío → nil. Un monto no válido lanza ArgumentError con el mensaje para la persona.
  def self.centavos_usd(texto)
    limpio = texto.to_s.strip.sub(/\A(?:US\$|USD|\$)\s*/i, "")
    centavos = Dinero.parse(limpio, maximo: nil)
    raise ArgumentError, "El monto pasa del máximo de #{Dinero.dolares(MAXIMO_USD_CENTAVOS)}" if centavos && centavos > MAXIMO_USD_CENTAVOS

    centavos
  rescue Dinero::Error
    raise ArgumentError, "Monto no válido: #{texto.to_s.strip.truncate(20).inspect} (escriba un monto en dólares como 25 o 1,250.50)"
  end

  def self.verificador_pago = Rails.application.message_verifier("plataforma/pago_suscripcion")

  def token_pago = Suscripcion.verificador_pago.generate([ id, ultimo_pago_id ], purpose: :registrar_pago)

  def registrar_pago!(monto_centavos:, meses:, metodo:, referencia:, nota:, pagado_el:, usuario:, token:, hoy: Date.current)
    visto = ultimo_pago_visto(token)
    raise PagoRechazado, "La fecha del pago no puede ser posterior a hoy." if pagado_el && pagado_el > hoy

    with_lock do
      nuevos = PagoSuscripcion.where(suscripcion_id: id).where("id > ?", visto).reorder(:id).to_a
      if nuevos.any?
        repetido = nuevos.find do |p|
          [ p.monto_centavos, p.meses, p.metodo, p.referencia.presence, p.pagado_el ] ==
            [ monto_centavos, meses, metodo, referencia.presence, pagado_el ]
        end
        return repetido if repetido

        raise PagoRechazado, "Se registró otro pago desde que abrió este formulario. Revise el historial y, si este es " \
                             "un pago distinto, regístrelo de nuevo."
      end

      pago = pagos.create!(empresa_id: empresa_id, monto_centavos: monto_centavos, meses: meses, metodo: metodo,
                           referencia: referencia.presence, nota: nota.presence, pagado_el: pagado_el, registrado_por: usuario)
      update!(pagado_hasta: [ hoy, vence_el ].max + pago.meses.months)
      pago
    end
  end

  def ultimo_pago_id = PagoSuscripcion.where(suscripcion_id: id).maximum(:id) || 0

  private def ultimo_pago_visto(token)
    suscripcion_id, visto = Suscripcion.verificador_pago.verified(token.to_s, purpose: :registrar_pago)
    unless suscripcion_id == id && visto.is_a?(Integer)
      raise PagoRechazado, "El formulario no es válido o es de otra suscripción. Recargue la página y vuelva a registrar el pago."
    end

    visto
  end
  # --- fin de los pagos de la suscripción -----------------------------------------------------------------------------

  def implementacion_pagada_centavos = pagos_implementacion.sum(:monto_centavos)
  def saldo_implementacion_centavos = [ implementacion_centavos - implementacion_pagada_centavos, 0 ].max

  private
    def con_alguna_fecha
      errors.add(:prueba_hasta, "o la fecha de pagado hasta: falta una de las dos") if vence_el.nil?
    end
end
