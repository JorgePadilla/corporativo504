# Cajas (puntos de emisión) de la empresa activa (frente admin).
class CajaPolicy < ApplicationPolicy
  def index? = permite?(:gestionar_cajas)
  def create? = permite?(:gestionar_cajas)
  def update? = permite?(:gestionar_cajas) && tienda_permitida?(record.tienda_id)
  # Reactivar la bodega inactiva asignada a la caja (sin el módulo inventario): quien puede editar la caja.
  def reactivar_bodega? = update?

  class Scope < Scope
    def resolve
      return scope.none if membresia.nil?

      membresia.tienda_id ? scope.where(tienda_id: membresia.tienda_id) : scope.all
    end
  end
end
