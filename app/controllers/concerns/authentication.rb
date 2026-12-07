# Generado por `bin/rails g authentication` y adaptado: Usuario / SesionUsuario,
# y solo usuarios activos (un usuario desactivado vuelve al login en su siguiente request).
module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Current.sesion_usuario ||= find_sesion_by_cookie
    end

    def find_sesion_by_cookie
      return unless (id = cookies.signed[:session_id])

      SesionUsuario.joins(:usuario).merge(Usuario.activos).includes(:usuario).find_by(id: id)
    end

    def request_authentication
      session[:return_to_after_authenticating] = request.url
      redirect_to new_session_path
    end

    def after_authentication_url
      session.delete(:return_to_after_authenticating) || root_url
    end

    # Con una sola membresía vigente, la empresa queda escogida de una vez.
    def start_new_session_for(usuario)
      vigentes = usuario.membresias_vigentes.to_a
      empresa_id = vigentes.first.empresa_id if vigentes.one?

      usuario.sesiones_usuario.create!(user_agent: request.user_agent, ip_address: request.remote_ip,
                                       empresa_id: empresa_id).tap do |sesion|
        Current.sesion_usuario = sesion
        cookies.signed.permanent[:session_id] = { value: sesion.id, httponly: true, same_site: :lax }
      end
    end

    def terminate_session
      Current.sesion_usuario&.destroy
      cookies.delete(:session_id)
      reset_session # ningún aviso (flash) ni dato de sesión pasa al siguiente usuario del navegador
    end
end
