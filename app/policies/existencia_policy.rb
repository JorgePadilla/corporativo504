# Frente inventario. Existencias por bodega: ver_inventario (admin, supervisor, bodeguero) y el módulo inventario.
# El Scope deja solo las existencias de las bodegas que la membresía puede ver.
class ExistenciaPolicy < ApplicationPolicy
  def index? = permite?(:ver_inventario) && modulo?(:inventario)

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(bodega_id: BodegaPolicy::Scope.new(membresia, Bodega).resolve.select(:id))
  end
end
