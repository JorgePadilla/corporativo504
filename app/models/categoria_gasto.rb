# Categoría de gasto (combustible, limpieza, agua, luz, alquiler, salarios...) con la cuenta de gasto a la que va.
# Las de caja chica (MovimientoCajaChica::CATEGORIAS) usan el mismo código.
class CategoriaGasto < ApplicationRecord
  acts_as_tenant :empresa

  belongs_to :cuenta_contable

  normalizes :nombre, with: ->(nombre) { nombre.to_s.squish }

  validates :codigo, presence: true, format: { with: /\A[a-z_]{2,30}\z/ }
  validates_uniqueness_to_tenant :codigo
  validates :nombre, presence: true, length: { maximum: 60 }
  valida_booleano :activa
  validate :cuenta_de_gasto

  scope :activas, -> { where(activa: true) }

  private
    def cuenta_de_gasto
      return if cuenta_contable&.acepta_movimiento? && (cuenta_contable.tipo_gasto? || cuenta_contable.tipo_costo?)

      errors.add(:cuenta_contable, "debe ser una cuenta de gasto o costo de movimiento")
    end
end
