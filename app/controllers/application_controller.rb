class ApplicationController < ActionController::Base
  include Authentication
  include EmpresaActiva
  include Pundit::Authorization

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  # Toda acción autoriza con Pundit (authorize / policy_scope). Las que no aplican lo dicen
  # explícitamente con skip_after_action :verify_authorized.
  after_action :verify_authorized

  rescue_from Pundit::NotAuthorizedError, with: :acceso_denegado

  private
    # Las políticas reciben la membresía activa (rol + tienda). nil fuera de una empresa.
    def pundit_user = Current.membresia

    def acceso_denegado
      respond_to do |format|
        format.html { render "errores/acceso_denegado", status: :forbidden }
        format.any { head :forbidden }
      end
    end
end
