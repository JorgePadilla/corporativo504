# Compra a un proveedor: encabezado de una entrada de inventario con varias líneas. Cada línea es un movimiento de
# kardex `compra` con `compra_id` (Inventario::Kardex.registrar!(compra:)). La foto de la factura del proveedor queda
# adjunta (Active Storage, sin variantes) y solo se sirve por el controlador de compras, que autoriza.
class Compra < ApplicationRecord
  include Compra::Registro

  acts_as_tenant :empresa

  belongs_to :bodega
  belongs_to :usuario, optional: true
  belongs_to :proveedor_registrado, class_name: "Proveedor", foreign_key: :proveedor_id,
                                    inverse_of: :compras, optional: true
  has_many :movimientos, class_name: "MovimientoInventario", dependent: :restrict_with_error
  has_one_attached :foto

  validates :proveedor, presence: true, length: { maximum: 120 }
  validates :referencia, length: { maximum: 120 }
  validates :total_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
