# Lo contado de un producto en un conteo físico (milésimas). sistema_milesimas se llena al cerrar el conteo.
class ConteoLinea < ApplicationRecord
  acts_as_tenant :empresa

  belongs_to :conteo_inventario
  belongs_to :producto

  validates :contado_milesimas, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :sistema_milesimas, numericality: { only_integer: true }, allow_nil: true
  validates :producto_id, uniqueness: { scope: :conteo_inventario_id }

  def diferencia_milesimas = sistema_milesimas && contado_milesimas - sistema_milesimas
end
