# Stock actual por bodega. Solo lo escribe Inventario::Kardex.registrar!.
class Existencia < ApplicationRecord
  include Existencia::Stock

  acts_as_tenant :empresa

  belongs_to :bodega
  belongs_to :producto

  validates :producto_id, uniqueness: { scope: :bodega_id }

  def bajo_minimo? = cantidad_milesimas <= producto.stock_minimo_milesimas
end
