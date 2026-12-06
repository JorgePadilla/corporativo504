# Orden de consumo interno: insumos que se gastan en la empresa sin venderse (guantes, resinas de una clínica).
# Cada línea es un movimiento de kardex `consumo` (salida) con `orden_consumo_id`. `numero` es correlativo por empresa.
class OrdenConsumo < ApplicationRecord
  include OrdenConsumo::Registro

  self.table_name = "ordenes_consumo"

  acts_as_tenant :empresa

  belongs_to :bodega
  belongs_to :usuario, optional: true
  has_many :movimientos, class_name: "MovimientoInventario", dependent: :restrict_with_error

  validates :numero, numericality: { only_integer: true, greater_than: 0 }
  validates_uniqueness_to_tenant :numero
end
