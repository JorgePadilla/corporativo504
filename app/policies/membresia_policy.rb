# Usuarios y membresías de la empresa activa (frente admin). Membresia no es tenant: la política exige que
# el registro sea de la empresa de la membresía activa, y el Scope filtra por empresa a mano.
class MembresiaPolicy < ApplicationPolicy
  def index? = permite?(:gestionar_usuarios)

  # Un admin limitado a una tienda solo da de alta en su tienda (lo valida el controlador al escoger tienda).
  def create? = permite?(:gestionar_usuarios)

  # Nadie cambia ni desactiva su propia membresía (evita quedarse sin administrador por error).
  def update? = gestiona?(record) && record.usuario_id != membresia.usuario_id
  def estado? = update?

  # La tienda que puede asignar el admin: cualquiera (nil = todas) o solo la suya si está limitado.
  def tienda_asignable?(tienda_id) = membresia.present? && (membresia.tienda_id.nil? || membresia.tienda_id == tienda_id)

  private
    def gestiona?(otra)
      permite?(:gestionar_usuarios) && otra.empresa_id == membresia.empresa_id && tienda_permitida?(otra.tienda_id)
    end

  public

  class Scope < Scope
    def resolve
      return scope.none if membresia.nil?

      propias = scope.where(empresa_id: membresia.empresa_id)
      membresia.tienda_id ? propias.where(tienda_id: membresia.tienda_id) : propias
    end
  end
end
