# Kardex. cantidad_milesimas con signo (+ entra, - sale). Se crea solo con Inventario::Kardex.registrar!.
class MovimientoInventario < ApplicationRecord
  include MovimientoInventario::Consulta

  self.table_name = "movimientos_inventario"

  acts_as_tenant :empresa

  belongs_to :bodega
  belongs_to :producto
  belongs_to :usuario, optional: true
  belongs_to :compra, optional: true
  belongs_to :orden_consumo, optional: true

  # consumo: insumos gastados en la empresa (orden de consumo, o la receta de un servicio vendido).
  TIPOS = %w[compra venta ajuste traslado_salida traslado_entrada devolucion anulacion consumo].freeze
  ENTRADAS = %w[compra traslado_entrada devolucion].freeze   # cantidad > 0
  SALIDAS = %w[venta traslado_salida consumo].freeze          # cantidad < 0
  CON_SIGNO_LIBRE = %w[ajuste anulacion].freeze               # cantidad != 0

  enum :tipo, TIPOS.index_by(&:itself), prefix: :tipo, validate: true

  validates :cantidad_milesimas, numericality: { only_integer: true, other_than: 0 }
  validates :costo_unit_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :signo_segun_tipo

  def readonly? = persisted? # el kardex no se edita

  private
    def signo_segun_tipo
      return if cantidad_milesimas.nil? || tipo.nil?

      if ENTRADAS.include?(tipo) && !cantidad_milesimas.positive?
        errors.add(:cantidad_milesimas, :greater_than, count: 0)
      elsif SALIDAS.include?(tipo) && !cantidad_milesimas.negative?
        errors.add(:cantidad_milesimas, :less_than, count: 0)
      end
    end
end
