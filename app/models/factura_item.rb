class FacturaItem < ApplicationRecord
  include FacturaItem::Linea

  self.table_name = "factura_items"

  acts_as_tenant :empresa

  belongs_to :factura
  belongs_to :producto, optional: true # nil solo en líneas fuera del catálogo

  enum :tipo_isv, { g15: "g15", g18: "g18", exento: "exento", exonerado: "exonerado" }, prefix: :isv, validate: true

  validates :descripcion, presence: true
  validates :cantidad_milesimas, numericality: { only_integer: true, greater_than: 0 }
  validates :precio_unit_centavos, :descuento_centavos, :costo_unit_centavos, :total_centavos,
            numericality: { only_integer: true }
end
