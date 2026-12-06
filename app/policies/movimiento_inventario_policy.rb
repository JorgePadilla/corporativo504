# Frente inventario. El kardex se lee con ver_kardex; cada movimiento manual tiene su permiso. Todo con el módulo
# inventario (las ventas descuentan stock igual en todos los planes).
# Ventas, anulaciones y devoluciones las registran pos y fiscal (no pasan por esta política).
#   authorize MovimientoInventario, :compra?
class MovimientoInventarioPolicy < ApplicationPolicy
  def index? = permite?(:ver_kardex) && modulo?(:inventario)
  def compra? = permite?(:registrar_compras) && modulo?(:inventario)
  def traslado? = permite?(:trasladar_inventario) && modulo?(:inventario)
  def ajuste? = permite?(:ajustar_inventario) && modulo?(:inventario)
  def consumo? = permite?(:registrar_consumo) && modulo?(:inventario)

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(bodega_id: BodegaPolicy::Scope.new(membresia, Bodega).resolve.select(:id))
  end
end
