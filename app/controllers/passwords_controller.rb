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
    if params[:password].blank?
      return rechazar_cambio("Escriba la contraseña nueva (mínimo #{Usuario::CLAVE_MINIMA} caracteres).")
    end
    # BCrypt no acepta el byte nulo (lanzaría ArgumentError): se rechaza como cualquier contraseña inválida.
    if params[:password].to_s.include?("\0") || params[:password_confirmation].to_s.include?("\0")
      return rechazar_cambio("La contraseña no puede llevar caracteres de control.")
    end

    # La confirmación es obligatoria: si no viene, no coincide.
    if @usuario.update(password: params[:password], password_confirmation: params[:password_confirmation].to_s)
      @usuario.sesiones_usuario.destroy_all
      redirect_to new_session_path, notice: "La contraseña se cambió."
    else
      rechazar_cambio(@usuario.errors.full_messages.to_sentence)
    end
  end

  private
    # Vuelve a pintar el formulario con el error; no cambia nada ni cierra sesiones.
    def rechazar_cambio(mensaje)
      flash.now[:alert] = mensaje
      render :edit, status: :unprocessable_entity
    end

    def set_usuario_by_token
      @usuario = Usuario.find_by_password_reset_token!(params[:token])
    rescue ActiveSupport::MessageVerifier::InvalidSignature
      redirect_to new_password_path, alert: "El enlace para cambiar la contraseña no es válido o ya venció."
    end
end
