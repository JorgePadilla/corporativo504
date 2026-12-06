# Frente inventario. El kardex se lee con ver_kardex; cada movimiento manual tiene su permiso.
# Ventas, anulaciones y devoluciones las registran pos y fiscal (no pasan por esta política).
#   authorize MovimientoInventario, :compra?
class MovimientoInventarioPolicy < ApplicationPolicy
  def index? = permite?(:ver_kardex)
  def compra? = permite?(:registrar_compras)
  def traslado? = permite?(:trasladar_inventario)
  def ajuste? = permite?(:ajustar_inventario)

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(bodega_id: BodegaPolicy::Scope.new(membresia, Bodega).resolve.select(:id))
  end
end
