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

  # Las pantallas son HTML. Una extensión en la URL que el controlador no sirve (p. ej. /fiscal/facturas/1/imprimir.json)
  # responde 406 antes de hacer nada; si no, un `render :new` explícito lanzaría MissingTemplate (500) y un POST .json
  # alcanzaría a escribir. Los controladores que exportan (reportes) agregan los suyos con `permitir_formatos`.
  class_attribute :formatos_permitidos, default: %i[html].freeze
  before_action :rechazar_formato_no_permitido

  def self.permitir_formatos(*formatos)
    self.formatos_permitidos = (formatos_permitidos + formatos).uniq.freeze
  end

  private
    def rechazar_formato_no_permitido
      extension = params[:format]
      return if extension.blank?
      return if Mime::Type.lookup_by_extension(extension.to_s)&.symbol.in?(formatos_permitidos)

      head :not_acceptable
    end

    # Las políticas reciben la membresía activa (rol + tienda). nil fuera de una empresa.
    def pundit_user = Current.membresia

    def acceso_denegado
      respond_to do |format|
        format.html { render "errores/acceso_denegado", status: :forbidden }
        format.any { head :forbidden }
      end
    end
end
