# Fijar la contraseña desde un formulario sin sesión (PasswordsController con el enlace de "¿Olvidó su contraseña?",
# InvitacionesController con el de la invitación). Mismas validaciones para los dos:
# vacía, byte nulo (BCrypt lanzaría ArgumentError) y confirmación obligatoria.
#
#   if fijar_contrasena(@usuario)   # true: guardada y sesiones cerradas
#     redirect_to ...
#   end                             # false: ya pintó :edit con el error (422), sin cambiar nada
module FijaContrasena
  extend ActiveSupport::Concern

  private
    def fijar_contrasena(usuario)
      if params[:password].blank?
        return rechazar_cambio("Escriba la contraseña nueva (mínimo #{Usuario::CLAVE_MINIMA} caracteres).")
      end
      if params[:password].to_s.include?("\0") || params[:password_confirmation].to_s.include?("\0")
        return rechazar_cambio("La contraseña no puede llevar caracteres de control.")
      end

      # La confirmación es obligatoria: si no viene, no coincide.
      if usuario.update(password: params[:password], password_confirmation: params[:password_confirmation].to_s)
        usuario.sesiones_usuario.destroy_all
        true
      else
        rechazar_cambio(usuario.errors.full_messages.to_sentence)
      end
    end

    # Vuelve a pintar el formulario con el error; no cambia nada ni cierra sesiones.
    def rechazar_cambio(mensaje)
      flash.now[:alert] = mensaje
      render :edit, status: :unprocessable_entity
      false
    end
end
