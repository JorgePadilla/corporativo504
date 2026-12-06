# Entradas y salidas de efectivo durante un turno (gastos, retiros, cambio).
class MovimientoCaja < ApplicationRecord
  include MovimientoCaja::Registro

  self.table_name = "movimientos_caja"

  acts_as_tenant :empresa

  belongs_to :sesion_caja
  belongs_to :usuario

  enum :tipo, { entrada: "entrada", salida: "salida" }, prefix: :tipo, validate: true

  validates :monto_centavos, numericality: { only_integer: true, greater_than: 0 }
  validates :motivo, presence: true
end
