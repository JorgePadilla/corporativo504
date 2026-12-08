# Proveedor de la empresa. El código (A–Z y 0–9, en mayúsculas) se imprime en la etiqueta junto al QR para saber a quién
# se le compró una llanta (garantías y devoluciones). La compra lo referencia (compras.proveedor_id) y además guarda su
# nombre como texto (compras.proveedor), que es lo que leen las compras anteriores a la tabla.
class Proveedor < ApplicationRecord
  acts_as_tenant :empresa

  has_many :compras, inverse_of: :proveedor_registrado, dependent: :restrict_with_error

  normalizes :codigo, with: ->(codigo) { codigo.to_s.strip.upcase }
  normalizes :nombre, with: ->(nombre) { nombre.to_s.squish }
  normalizes :rtn, with: ->(rtn) { rtn.to_s.gsub(/\D/, "").presence }

  validates :codigo, presence: true, length: { maximum: 12 },
                     format: { with: /\A[A-Z0-9]+\z/, message: "solo puede llevar letras sin tilde y números" }
  validates_uniqueness_to_tenant :codigo
  validates :nombre, presence: true, length: { maximum: 120 }
  validates :rtn, length: { is: 14 }, allow_nil: true
  validates :telefono, :contacto, length: { maximum: 120 }
  validates :notas, length: { maximum: 1_000 }
  valida_booleano :activo

  scope :activos, -> { where(activo: true) }
  scope :por_nombre, -> { order(:nombre) }

  def opcion = "#{codigo} · #{nombre}"
end
