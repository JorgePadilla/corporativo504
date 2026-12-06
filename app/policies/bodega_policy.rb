# Frente inventario. Ver bodegas: ver_inventario; crear y editar: gestionar_bodegas (solo admin).
# El Scope limita a las bodegas de la tienda de la membresía, si está limitada a una tienda
# (supervisor de la Tienda Centro: solo las bodegas de esa tienda) y a las tiendas con el módulo inventario.
class BodegaPolicy < ApplicationPolicy
  def index? = permite?(:ver_inventario) && modulo?(:inventario)
  def create? = permite?(:gestionar_bodegas) && modulo?(:inventario)
  def update? = create? && tienda_permitida?(record.tienda_id) && membresia.tiendas_con_modulo(:inventario).include?(record.tienda_id)

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none if membresia.nil?

      scope.where(tienda_id: membresia.tiendas_con_modulo(:inventario))
    end
  end
end
