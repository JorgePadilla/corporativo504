# Tiendas de la empresa activa (frente admin). Plan y módulos solo los cambia la consola plataforma
# (Plataforma::TiendaPolicy).
class TiendaPolicy < ApplicationPolicy
  def index? = permite?(:gestionar_tiendas)
  # Crear tiendas es para un admin de toda la empresa, no para uno limitado a una tienda.
  def create? = permite?(:gestionar_tiendas) && membresia.tienda_id.nil?
  def update? = permite?(:gestionar_tiendas) && tienda_permitida?(record.id)
  # Activar o desactivar una tienda es para un admin de toda la empresa: uno limitado a su tienda se dejaría
  # fuera a sí mismo y a todo su personal (lo mismo que MembresiaPolicy evita con la propia membresía).
  def cambiar_estado? = update? && membresia.tienda_id.nil?

  class Scope < Scope
    def resolve
      return scope.none if membresia.nil?

      membresia.tienda_id ? scope.where(id: membresia.tienda_id) : scope.all
    end
  end
end
