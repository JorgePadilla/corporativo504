# Frente compras. Registrar, ver el listado, el detalle y la foto: registrar_compras (admin y bodeguero) y el módulo
# inventario, igual que MovimientoInventarioPolicy#compra?. Una compra se ve solo si su bodega está entre las que la
# membresía puede ver (BodegaPolicy::Scope: su tienda y con el módulo inventario).
#   authorize ::Compra            # index? / create?
#   authorize compra, :foto?
class CompraPolicy < ApplicationPolicy
  def index? = permite?(:registrar_compras) && modulo?(:inventario)
  def create? = index?
  def show? = index? && bodega_permitida?
  def foto? = show?

  private
    def bodega_permitida?
      return false unless record.is_a?(Compra)

      BodegaPolicy::Scope.new(membresia, Bodega).resolve.exists?(id: record.bodega_id)
    end

  public

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(bodega_id: BodegaPolicy::Scope.new(membresia, Bodega).resolve.select(:id))
  end
end
