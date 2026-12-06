# Precio con ISV incluido (centavos). costo_centavos = costo promedio (lo mantiene Inventario::Kardex).
class Producto < ApplicationRecord
  include Producto::Inventariable

  acts_as_tenant :empresa

  has_many :existencias, dependent: :restrict_with_error
  has_many :movimientos_inventario, class_name: "MovimientoInventario", dependent: :restrict_with_error

  # g15 / g18 / exento. En invoicehn: :gravado_15, :gravado_18, :exento.
  enum :tipo_isv, { g15: "g15", g18: "g18", exento: "exento" }, prefix: :isv, validate: true

  TRATAMIENTO_INVOICEHN = { "g15" => :gravado_15, "g18" => :gravado_18, "exento" => :exento }.freeze

  validates :codigo, :nombre, :unidad, presence: true
  valida_booleano :activo
  validates_uniqueness_to_tenant :codigo
  validates :precio_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :costo_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :stock_minimo_milesimas, numericality: { only_integer: true }

  scope :activos, -> { where(activo: true) }

  def tratamiento_isv = TRATAMIENTO_INVOICEHN.fetch(tipo_isv)
end
