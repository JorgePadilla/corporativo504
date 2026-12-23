# Línea de un Recibo tal como se cobró: descripción, tarifa de ISV, precio, descuento y costo de ese momento.
# La factura que sale del recibo (Ventas::FacturarRecibo) se emite con estos valores, no con los del catálogo del día.
class ReciboItem < ApplicationRecord
  self.table_name = "recibo_items"

  acts_as_tenant :empresa

  belongs_to :recibo
  belongs_to :producto

  enum :tipo_isv, { g15: "g15", g18: "g18", exento: "exento", exonerado: "exonerado" }, prefix: :isv, validate: true

  validates :descripcion, :unidad, presence: true
  validates :cantidad_milesimas, numericality: { only_integer: true, greater_than: 0 }
  validates :precio_unit_centavos, :descuento_centavos, :costo_unit_centavos, :total_centavos,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  before_update { raise ActiveRecord::ReadOnlyRecord, "La línea de un recibo no se modifica" }
end
