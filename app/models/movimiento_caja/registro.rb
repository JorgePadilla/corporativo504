# Frente dueño: caja (docs/CONTRATOS.md). Entradas y salidas de efectivo del turno, con motivo.
#
#   MovimientoCaja.registrar!(sesion_caja:, tipo: :salida, monto_centavos: 25_000, motivo: "Compra de hielo",
#                             usuario: Current.usuario)
#
# Solo en un turno abierto. Entran al efectivo esperado del cierre (v_cierre_sesion.neto_movimientos).
# Una salida no puede pasar del efectivo que debería haber en la gaveta (el esperado en vivo).
# Las dos reglas se leen de la base dentro de la transacción del save: SQLite la abre IMMEDIATE, así que un
# cierre en otra pestaña no se cuela entre la validación y el INSERT.
module MovimientoCaja::Registro
  extend ActiveSupport::Concern

  MOTIVO_MAXIMO = 200

  included do
    validates :motivo, length: { maximum: MOTIVO_MAXIMO }
    validates :monto_centavos, numericality: { less_than_or_equal_to: Cajas::Monto::MAXIMO_CENTAVOS }, allow_nil: true
    validate :turno_abierto, on: :create
    validate :salida_cubierta, on: :create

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
    # Se relee de la base: el objeto cargado puede ser de antes de un cierre hecho en otra pestaña.
    def turno_abierto
      errors.add(:base, "El turno de caja ya está cerrado.") if sesion_caja_id && !SesionCaja.abierta.exists?(id: sesion_caja_id)
    end

    # Sin el monto en el mensaje: el cajero cuenta a ciegas y no debe ver el efectivo esperado.
    # Con el turno cerrado no dice nada: ya lo dice turno_abierto.
    def salida_cubierta
      return unless tipo_salida? && monto_centavos.is_a?(Integer) && sesion_caja_id

      esperado = CierreSesion.where(sesion_id: sesion_caja_id, cerrada_at: nil).pick(:efectivo_esperado_calculado_centavos)
      return if esperado.nil?

      errors.add(:base, "La salida es mayor que el efectivo que debería haber en la caja.") if monto_centavos > esperado
    end
end
