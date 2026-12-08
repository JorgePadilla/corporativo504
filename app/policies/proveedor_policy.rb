# Frente proveedores. Ver el listado: gestionar_proveedores o registrar_compras (quien registra una compra escoge el
# proveedor); crear, editar y desactivar: gestionar_proveedores (admin y bodeguero). Todo con el módulo inventario.
# No se borran (tienen compras): se desactivan. El aislamiento entre empresas lo hace acts_as_tenant.
#   authorize Proveedor            # index? / create?
#   authorize proveedor            # update?
class ProveedorPolicy < ApplicationPolicy
  def index? = (permite?(:gestionar_proveedores) || permite?(:registrar_compras)) && modulo?(:inventario)
  def create? = permite?(:gestionar_proveedores) && modulo?(:inventario)
  def update? = create?

  class Scope < ApplicationPolicy::Scope
    def resolve = membresia.nil? ? scope.none : scope.all
  end
end
