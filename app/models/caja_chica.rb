# Caja chica de una tienda: un fondo fijo (por ejemplo L 1,000) aparte del efectivo de ventas. Los gastos lo bajan y las
# reposiciones lo suben; una reposición sacada de la caja de ventas queda además como salida del turno (movimiento_caja).
class CajaChica < ApplicationRecord
  self.table_name = "cajas_chicas"

  acts_as_tenant :empresa

  belongs_to :tienda
  has_many :movimientos, class_name: "MovimientoCajaChica", dependent: :restrict_with_error

  validates :fondo_centavos, numericality: { only_integer: true, greater_than: 0 }
  validates :tienda_id, uniqueness: true
  valida_booleano :activa

  # fondo − gastos + reposiciones ± ajustes (el ajuste guarda su signo).
  def saldo_centavos
    gastos, entradas = movimientos.group(:tipo).sum(:monto_centavos).values_at("gasto", "reposicion")
    fondo_centavos - gastos.to_i + entradas.to_i + movimientos.where(tipo: "ajuste").sum(:monto_centavos)
  end
end
