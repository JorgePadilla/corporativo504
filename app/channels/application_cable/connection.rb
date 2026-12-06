module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_usuario

    def connect
      set_current_usuario || reject_unauthorized_connection
    end

    private
      def set_current_usuario
        if (sesion = SesionUsuario.find_by(id: cookies.signed[:session_id]))
          self.current_usuario = sesion.usuario if sesion.usuario.activo?
        end
      end
  end
end
