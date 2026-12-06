# Frente dueño: caja (docs/CONTRATOS.md). Entradas y salidas de efectivo del turno, con motivo.
#
#   MovimientoCaja.registrar!(sesion_caja:, tipo: :salida, monto_centavos: 25_000, motivo: "Compra de hielo",
#                             usuario: Current.usuario)
#
# Solo en un turno abierto. Entran al efectivo esperado del cierre (v_cierre_sesion.neto_movimientos).
module MovimientoCaja::Registro
  extend ActiveSupport::Concern

  MOTIVO_MAXIMO = 200

  included do
    validates :motivo, length: { maximum: MOTIVO_MAXIMO }
    validate :turno_abierto, on: :create

    scope :recientes, -> { order(created_at: :desc, id: :desc) }
  end

  class_methods do
    def registrar!(sesion_caja:, tipo:, monto_centavos:, motivo:, usuario:)
      create!(sesion_caja: sesion_caja, tipo: tipo.to_s, monto_centavos: monto_centavos,
              motivo: motivo.to_s.strip, usuario: usuario)
    end
  end

  # Con signo para mostrar: entrada +, salida −.
  def monto_con_signo_centavos = tipo_salida? ? -monto_centavos : monto_centavos

  private
    def turno_abierto
      errors.add(:base, "El turno de caja ya está cerrado.") if sesion_caja && !sesion_caja.abierta?
    end
end
