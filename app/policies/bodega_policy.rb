# Frente inventario. Ver bodegas: ver_inventario; crear y editar: gestionar_bodegas (solo admin).
# El Scope limita a las bodegas de la tienda de la membresía, si está limitada a una tienda
# (supervisor de la Tienda Centro: solo las bodegas de esa tienda).
class BodegaPolicy < ApplicationPolicy
  def index? = permite?(:ver_inventario)
  def create? = permite?(:gestionar_bodegas)
  def update? = create? && tienda_permitida?(record.tienda_id)

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none if membresia.nil?

      membresia.tienda_id ? scope.where(tienda_id: membresia.tienda_id) : scope.all
    end
  end
end
