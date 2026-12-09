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

  def implementacion_pagada_centavos = pagos_implementacion.sum(:monto_centavos)
  def saldo_implementacion_centavos = [ implementacion_centavos - implementacion_pagada_centavos, 0 ].max

  private
    def con_alguna_fecha
      errors.add(:prueba_hasta, "o la fecha de pagado hasta: falta una de las dos") if vence_el.nil?
    end
end
