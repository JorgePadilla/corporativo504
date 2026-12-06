# Datos del emisor de la empresa activa (frente admin). La consola plataforma usa Plataforma::EmpresaPolicy.
class EmpresaPolicy < ApplicationPolicy
  def show? = permite?(:configurar_empresa) && propia?
  def update? = show?

  private
    def propia? = membresia.present? && record.id == membresia.empresa_id
end
