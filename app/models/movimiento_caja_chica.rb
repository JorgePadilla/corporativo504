# Gasto, reposición o ajuste de una caja chica. monto_centavos es positivo en gastos y reposiciones; el ajuste lleva signo.
class MovimientoCajaChica < ApplicationRecord
  self.table_name = "movimientos_caja_chica"

  CATEGORIAS = %w[combustible limpieza alimentacion mensajeria papeleria mantenimiento otro].freeze

  acts_as_tenant :empresa

  belongs_to :caja_chica
  belongs_to :usuario
  belongs_to :movimiento_caja, optional: true
  has_one_attached :comprobante

  enum :tipo, { gasto: "gasto", reposicion: "reposicion", ajuste: "ajuste" }, prefix: :tipo, validate: true

  validates :monto_centavos, numericality: { only_integer: true, other_than: 0 }
  validates :monto_centavos, numericality: { greater_than: 0 }, unless: :tipo_ajuste?
  validates :categoria, inclusion: { in: CATEGORIAS }, if: :tipo_gasto?
  validates :descripcion, presence: true, length: { maximum: 200 }
end
