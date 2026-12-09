# Frente plataforma-implementacion (docs/CONTRATOS.md, "Consola de super admin"): la implementación pactada con la
# empresa (pago único, en centavos de lempiras) y sus abonos (PagoImplementacion). Un pago único es un abono por el
# saldo completo.
#
#   resultado = suscripcion.registrar_abono!(monto_centavos: 400_000, metodo: "transferencia", referencia: "BAC 123",
#                                            nota: nil, pagado_el: Date.current, usuario: Current.usuario,
#                                            ultimo_abono_visto: 0) # id del último abono que vio la pantalla (0: ninguno)
#   resultado.abono      # => PagoImplementacion guardado
#   resultado.repetido?  # => true si era un doble envío y se devolvió el abono que ya estaba
#
# Si el abono no se puede registrar lanza ActiveRecord::RecordInvalid con el abono (sin guardar) y el motivo en
# español en sus errores: pasa del saldo pendiente, no hay monto pactado, fecha futura o un campo no válido.
#
# Saldo: se lee de la base dentro de la transacción, con la fila de la suscripción bloqueada y releída (with_lock;
# en SQLite Rails abre la transacción con BEGIN IMMEDIATE, así que dos abonos a la vez van uno tras otro): un abono
# nunca pasa del saldo pendiente, aunque lleguen dos a la vez o el pactado cambie mientras se llena el formulario.
#
# Doble envío (doble clic, reenvío del formulario) sin columna nueva, como `serie_vista` en Ventas::Cobrar: la pantalla
# manda `ultimo_abono_visto`, el id del abono más nuevo de esta suscripción cuando se cargó (0 si no había). Dentro de la
# transacción, si después de ese id ya hay un abono igual (mismo monto, método, referencia, fecha y usuario), es el mismo
# envío: se devuelve ese abono (repetido? = true) sin crear otro. Dos abonos iguales hechos desde dos cargas de la
# pantalla sí se registran los dos. Sin `ultimo_abono_visto` (nil) solo se aplica el tope del saldo.
module Suscripcion::Implementacion
  extend ActiveSupport::Concern

  ESTADOS_IMPLEMENTACION = %i[sin_pactar pendiente pagada].freeze
  # Texto de cada método de PagoSuscripcion::METODOS para la consola.
  METODOS_ABONO = { "transferencia" => "Transferencia", "deposito" => "Depósito", "efectivo" => "Efectivo",
                    "otro" => "Otro" }.freeze

  Resultado = Data.define(:abono, :repetido) do
    def repetido? = repetido
  end

  NOTAS_MAXIMO = 2_000
  NOTA_ABONO_MAXIMO = 500

  included do
    validates :implementacion_notas, length: { maximum: NOTAS_MAXIMO }, if: :implementacion_notas_changed?
    validate :pactado_no_menor_que_lo_abonado, if: :implementacion_centavos_changed?
  end

  # :sin_pactar (pactado 0), :pagada (saldo 0) o :pendiente.
  def estado_implementacion
    return :sin_pactar if implementacion_centavos.to_i.zero?

    saldo_implementacion_centavos.zero? ? :pagada : :pendiente
  end

  def registrar_abono!(monto_centavos:, metodo:, pagado_el:, usuario:, referencia: nil, nota: nil, ultimo_abono_visto: nil)
    with_lock do
      abono = PagoImplementacion.new(suscripcion: self, empresa_id: empresa_id, monto_centavos: monto_centavos,
                                     metodo: metodo.to_s, referencia: referencia.to_s.strip.presence,
                                     nota: nota.to_s.strip.presence, pagado_el: pagado_el, registrado_por: usuario)
      repetido = ultimo_abono_visto && abono_repetido(abono, ultimo_abono_visto)
      next Resultado.new(abono: repetido, repetido: true) if repetido

      rechazar_abono!(abono)
      abono.save!
      pagos_implementacion.reset
      Resultado.new(abono: abono, repetido: false)
    end
  end

  private
    # Un abono de esta suscripción guardado después del último que vio la pantalla e igual al que llega.
    def abono_repetido(abono, ultimo_abono_visto)
      PagoImplementacion.where(suscripcion_id: id, id: (ultimo_abono_visto.to_i + 1)..).find_by(
        monto_centavos: abono.monto_centavos, metodo: abono.metodo, referencia: abono.referencia,
        pagado_el: abono.pagado_el, registrado_por_id: abono.registrado_por&.id
      )
    end

    # Reglas que dependen de la base (saldo) o del día (fecha), además de las validaciones de PagoImplementacion.
    def rechazar_abono!(abono)
      abono.validate
      abono.errors.add(:nota, :too_long, count: NOTA_ABONO_MAXIMO) if abono.nota.to_s.length > NOTA_ABONO_MAXIMO
      if abono.pagado_el && abono.pagado_el > Date.current
        abono.errors.add(:pagado_el, "no puede ser una fecha futura")
      end
      if abono.errors[:monto_centavos].empty?
        motivo = motivo_saldo(abono.monto_centavos)
        abono.errors.add(:base, motivo) if motivo
      end
      raise ActiveRecord::RecordInvalid, abono if abono.errors.any?
    end

    # nil si el monto cabe en el saldo pendiente (leído de la base, sin el tope en 0 de saldo_implementacion_centavos).
    def motivo_saldo(monto_centavos)
      return "Primero escriba el monto pactado de la implementación." if implementacion_centavos.zero?

      saldo = implementacion_centavos - PagoImplementacion.where(suscripcion_id: id).sum(:monto_centavos)
      return "La implementación ya está pagada: no queda saldo pendiente." unless saldo.positive?
      return if monto_centavos <= saldo

      "El abono de #{Dinero.lempiras(monto_centavos)} pasa del saldo pendiente de #{Dinero.lempiras(saldo)}."
    end

    def pactado_no_menor_que_lo_abonado
      return if implementacion_centavos.nil? || new_record?

      abonado = PagoImplementacion.where(suscripcion_id: id).sum(:monto_centavos)
      return if implementacion_centavos >= abonado

      errors.add(:implementacion_centavos, "no puede ser menor que lo ya abonado (#{Dinero.lempiras(abonado)})")
    end
end
