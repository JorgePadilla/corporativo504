class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  permitir_sin_empresa
  skip_after_action :verify_authorized
  rate_limit to: 10, within: 3.minutes, only: :create,
             with: -> { redirect_to new_session_path, alert: "Demasiados intentos. Espere unos minutos." }

  layout "sesion"

  def new
  end

  def create
    # BCrypt lanza ArgumentError con un byte nulo: esa contraseña nunca puede ser correcta.
    clave = params[:password].to_s
    usuario = Usuario.authenticate_by(email: params[:email].to_s, password: clave) unless clave.include?("\0")
    if usuario&.activo?
      start_new_session_for usuario
      redirect_to destino_despues_del_login(usuario)
    else
      redirect_to new_session_path, alert: "Correo o contraseña incorrectos."
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end

  private
    def destino_despues_del_login(usuario)
      return after_authentication_url if Current.sesion_usuario.empresa_id

      if usuario.membresias_vigentes.exists? then seleccion_empresa_path
      elsif usuario.plataforma? then plataforma_root_path
      else sin_acceso_path
      end
    end
end
