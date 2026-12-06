# Usuario sin ninguna membresía vigente y que no es de plataforma.
class SinAccesoController < ApplicationController
  permitir_sin_empresa
  skip_after_action :verify_authorized

  layout "sesion"

  def show
    redirect_to root_path if Current.usuario.membresias_vigentes.exists? || Current.usuario.plataforma?
  end
end
