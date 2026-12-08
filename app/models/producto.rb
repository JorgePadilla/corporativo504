# Precio con ISV incluido (centavos). costo_centavos = costo promedio (lo mantiene Inventario::Kardex).
# `servicio`: no lleva stock (consulta, limpieza); Inventario::Kardex lo rechaza. Su receta (receta_items) dice qué
# insumos gasta cada unidad vendida.
class Producto < ApplicationRecord
  include Producto::Inventariable
  include Producto::Servicio

  acts_as_tenant :empresa

  has_many :existencias, dependent: :restrict_with_error
  has_many :movimientos_inventario, class_name: "MovimientoInventario", dependent: :restrict_with_error
  has_many :receta_items, dependent: :destroy
  has_many :usos_en_recetas, class_name: "RecetaItem", foreign_key: :insumo_id, dependent: :restrict_with_error

  # g15 / g18 / exento. En invoicehn: :gravado_15, :gravado_18, :exento.
  enum :tipo_isv, { g15: "g15", g18: "g18", exento: "exento" }, prefix: :isv, validate: true

  # Llantas: nueva o usada (opcional). La medida ("205/55R16") es texto libre y sirve de talla en otros giros.
  enum :condicion, { nueva: "nueva", usada: "usada" }, prefix: :condicion, validate: { allow_nil: true }
  normalizes :medida, with: ->(medida) { medida.to_s.squish.upcase.presence }

  TRATAMIENTO_INVOICEHN = { "g15" => :gravado_15, "g18" => :gravado_18, "exento" => :exento }.freeze

  validates :codigo, :nombre, :unidad, presence: true
  valida_booleano :activo
  valida_booleano :servicio
  validates_uniqueness_to_tenant :codigo
  validates :precio_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :costo_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :stock_minimo_milesimas, numericality: { only_integer: true }
  validates :medida, length: { maximum: 40 }

  scope :activos, -> { where(activo: true) }
  scope :servicios, -> { where(servicio: true) }
  scope :con_stock, -> { where(servicio: false) }

  def tratamiento_isv = TRATAMIENTO_INVOICEHN.fetch(tipo_isv)
end
