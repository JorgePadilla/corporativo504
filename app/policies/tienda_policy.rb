# Tiendas de la empresa activa (frente admin). Plan y módulos solo los cambia la consola plataforma
# (Plataforma::TiendaPolicy).
class TiendaPolicy < ApplicationPolicy
  def index? = permite?(:gestionar_tiendas)
  # Crear tiendas es para un admin de toda la empresa, no para uno limitado a una tienda.
  def create? = permite?(:gestionar_tiendas) && membresia.tienda_id.nil?
  def update? = permite?(:gestionar_tiendas) && tienda_permitida?(record.id)

  class Scope < Scope
    def resolve
      return scope.none if membresia.nil?

      membresia.tienda_id ? scope.where(id: membresia.tienda_id) : scope.all
    end
  end
end
