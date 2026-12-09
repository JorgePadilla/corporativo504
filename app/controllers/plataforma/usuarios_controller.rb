# Consola plataforma (frente plataforma-panel): pestaña "Usuarios" de una empresa, con todas sus membresías (rol,
# tienda, activa y último acceso). Solo lectura: los usuarios los da de alta el admin de la empresa.
class Plataforma::UsuariosController < Plataforma::BaseController
  around_action :con_tenant_de_la_empresa

  def index
    authorize [ :plataforma, Membresia ], :index?
    @membresias = Membresia.de_empresa(@empresa).joins(:usuario).includes(:usuario, :tienda)
                           .order(Usuario.arel_table[:nombre], :id).to_a
  end
end
