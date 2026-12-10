# Crear la contraseña con el enlace de la invitación (InvitacionesMailer#bienvenida), sin sesión. El token
# (Usuario generates_token_for :invitacion) vale Usuario::INVITACION_VIGENCIA y deja de servir al crear la contraseña.
# Al guardarla entra directo, como un login.
class InvitacionesController < ApplicationController
  include FijaContrasena

  allow_unauthenticated_access
  permitir_sin_empresa
  skip_after_action :verify_authorized
  before_action :cargar_invitacion
  rate_limit to: 10, within: 3.minutes, only: :update,
             with: -> { redirect_to new_session_path, alert: "Demasiados intentos. Espere unos minutos." }

  layout "sesion"

  def edit
  end

  def update
    return unless fijar_contrasena(@usuario) # cierra cualquier otra sesión de la cuenta

    start_new_session_for @usuario
    # Igual que SessionsController#create: con una sola empresa ya quedó escogida; si no, a escogerla.
    destino = Current.sesion_usuario.empresa_id ? after_authentication_url : destino_sin_empresa
    redirect_to destino, notice: "Bienvenido, #{@usuario.nombre}. Su contraseña quedó creada."
  end

  private
    # Vencido, alterado, ya usado (la contraseña cambió), una cuenta que ya no está pendiente o un usuario
    # desactivado: todos al mismo aviso.
    def cargar_invitacion
      @usuario = Usuario.find_by_token_for(:invitacion, params[:token].to_s)
      if @usuario&.activo? && @usuario.pendiente_de_invitacion?
        @membresias = @usuario.membresias_vigentes.to_a
      else
        redirect_to new_password_path, alert: "El enlace de invitación venció o ya se usó. " \
                                              "Pida uno nuevo con «¿Olvidó su contraseña?» o a su administrador."
      end
    end
end
