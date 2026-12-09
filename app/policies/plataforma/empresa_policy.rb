# Empresas en la consola plataforma: crear, editar, activar y desactivar, y aplicar un plan a todas sus tiendas.
class Plataforma::EmpresaPolicy < Plataforma::BasePolicy
  def estado? = plataforma?
  def aplicar_plan? = plataforma?
end
