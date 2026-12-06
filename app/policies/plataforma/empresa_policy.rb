# Empresas en la consola plataforma: crear, editar, activar y desactivar.
class Plataforma::EmpresaPolicy < Plataforma::BasePolicy
  def estado? = plataforma?
end
