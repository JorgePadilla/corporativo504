# Consola plataforma (frente plataforma-panel): pestaña "Usuarios" de una empresa, con todas sus membresías (rol,
# tienda, activa y último acceso). Los usuarios los da de alta el admin de la empresa; aquí solo se puede
# "Reenviar invitación" a una cuenta pendiente (frente correo-invitaciones).
class Plataforma::UsuariosController < Plataforma::BaseController
  around_action :con_tenant_de_la_empresa

  def index
    authorize [ :plataforma, Membresia ], :index?
    @membresias = Membresia.de_empresa(@empresa).joins(:usuario).includes(:usuario, :tienda)
                           .order(Usuario.arel_table[:nombre], :id).to_a
  end

  # La membresía se busca dentro de la empresa de la ruta: con otra empresa, 404.
  def reenviar_invitacion
    authorize [ :plataforma, Membresia ], :update?
    membresia = Membresia.de_empresa(@empresa).find(params[:id])
    usuario = membresia.usuario
    resultado = usuario.reenviar_invitacion!(membresia: membresia, invitado_por: Current.usuario)
    redirect_to plataforma_empresa_usuarios_path(@empresa),
                (resultado == :enviada ? :notice : :alert) => usuario.aviso_reenvio_invitacion(resultado)
  end
end
