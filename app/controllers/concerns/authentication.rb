# Generado por `bin/rails g authentication` y adaptado: Usuario / SesionUsuario,
# y solo usuarios activos (un usuario desactivado vuelve al login en su siguiente request).
module Authentication
  extend ActiveSupport::Concern

  # usuarios.ultimo_acceso_at (consola plataforma, pestaña "Usuarios") se escribe como máximo una vez en este lapso.
  ULTIMO_ACCESO_CADA = 5.minutes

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

    # La sesión se busca en la cookie una vez por request; solo entonces se anota el último acceso.
    def resume_session
      Current.sesion_usuario ||= find_sesion_by_cookie&.tap { |sesion| registrar_ultimo_acceso(sesion.usuario) }
    end

    # Barato y seguro: compara en Ruby con lo que ya se cargó (sin consulta extra), escribe con update_column (sin
    # validaciones, callbacks ni updated_at) y, si la base no puede escribir, el request sigue igual.
    def registrar_ultimo_acceso(usuario)
      return if usuario.ultimo_acceso_at&.after?(ULTIMO_ACCESO_CADA.ago)

      usuario.update_column(:ultimo_acceso_at, Time.current)
    rescue ActiveRecord::ActiveRecordError => error
      Rails.logger.warn("No se anotó el último acceso del usuario #{usuario.id}: #{error.class}")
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

    # Con una sola membresía vigente, la empresa queda escogida de una vez. Entrar también cuenta como último acceso
    # (así el primer request después del login no escribe).
    def start_new_session_for(usuario)
      vigentes = usuario.membresias_vigentes.to_a
      empresa_id = vigentes.first.empresa_id if vigentes.one?
      registrar_ultimo_acceso(usuario)

      usuario.sesiones_usuario.create!(user_agent: request.user_agent, ip_address: request.remote_ip,
                                       empresa_id: empresa_id).tap do |sesion|
        Current.sesion_usuario = sesion
        cookies.signed.permanent[:session_id] = { value: sesion.id, httponly: true, same_site: :lax }
      end
    end

    def terminate_session
      cerrar_acceso_soporte
      Current.sesion_usuario&.destroy
      cookies.delete(:session_id)
      reset_session # ningún aviso (flash) ni dato de sesión pasa al siguiente usuario del navegador
    end

    # "Entrar como soporte": salir de soporte o cerrar sesión anota el fin del acceso de esta sesión.
    def cerrar_acceso_soporte
      id = session.delete(:acceso_soporte_id)
      return unless id && Current.usuario

      AccesoSoporte.find_by(id: id, usuario_id: Current.usuario.id)&.cerrar!
    end
end
