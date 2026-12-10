class CotizacionItem < ApplicationRecord
  self.table_name = "cotizacion_items"

  acts_as_tenant :empresa

  belongs_to :cotizacion
  belongs_to :producto

  enum :tipo_isv, { g15: "g15", g18: "g18", exento: "exento" }, prefix: :isv, validate: true

  validates :descripcion, :unidad, presence: true
  validates :cantidad_milesimas, numericality: { only_integer: true, greater_than: 0 }
  validates :precio_unit_centavos, :descuento_centavos, :total_centavos,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
