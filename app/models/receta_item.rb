# Receta de un servicio: cada fila dice cuánto de un insumo (producto con stock) gasta una unidad del servicio.
# Al vender el servicio, pos registra kardex `consumo` de cada insumo (cantidad vendida × cantidad_milesimas / 1000).
class RecetaItem < ApplicationRecord
  include RecetaItem::Receta

  acts_as_tenant :empresa

  belongs_to :producto
  belongs_to :insumo, class_name: "Producto"

  validates :cantidad_milesimas, numericality: { only_integer: true, greater_than: 0 }
  validates_uniqueness_to_tenant :insumo_id, scope: :producto_id
end
