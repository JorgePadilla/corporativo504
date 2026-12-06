# Generado por `bin/rails g authentication`, adaptado a Usuario y al español.
class PasswordsController < ApplicationController
  allow_unauthenticated_access
  permitir_sin_empresa
  skip_after_action :verify_authorized
  before_action :set_usuario_by_token, only: %i[ edit update ]
  rate_limit to: 10, within: 3.minutes, only: :create,
             with: -> { redirect_to new_password_path, alert: "Demasiados intentos. Espere unos minutos." }

  layout "sesion"

  def new
  end

  def create
    if (usuario = Usuario.find_by(email: params[:email]))
      PasswordsMailer.reset(usuario).deliver_later
    end

    redirect_to new_session_path, notice: "Si el correo existe, le enviamos instrucciones para cambiar la contraseña."
  end

  def edit
  end

  def update
    if @usuario.update(params.permit(:password, :password_confirmation))
      @usuario.sesiones_usuario.destroy_all
      redirect_to new_session_path, notice: "La contraseña se cambió."
    else
      redirect_to edit_password_path(params[:token]), alert: "Las contraseñas no coinciden."
    end
  end

  private
    def set_usuario_by_token
      @usuario = Usuario.find_by_password_reset_token!(params[:token])
    rescue ActiveSupport::MessageVerifier::InvalidSignature
      redirect_to new_password_path, alert: "El enlace para cambiar la contraseña no es válido o ya venció."
    end
end
