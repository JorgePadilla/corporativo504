# Pantalla para escoger la empresa activa (usuarios con varias membresías vigentes).
# Lee Membresia y Empresa, que no son tenant: funciona sin empresa fijada.
class SeleccionEmpresaController < ApplicationController
  permitir_sin_empresa
  skip_after_action :verify_authorized

  layout "sesion"

  def show
    @membresias = Current.usuario.membresias_vigentes.to_a
    if @membresias.empty?
      redirect_to destino_sin_empresa
    elsif @membresias.one? && !Current.usuario.plataforma?
      # Una sola empresa: no hay nada que escoger.
      Current.sesion_usuario.update!(empresa_id: @membresias.first.empresa_id)
      redirect_to root_path
    end
  end

  def update
    membresia = Current.usuario.membresias_vigentes.find_by(empresa_id: params[:empresa_id])
    if membresia
      Current.sesion_usuario.update!(empresa_id: membresia.empresa_id)
      redirect_to root_path, notice: "Trabajando en #{membresia.empresa.nombre_visible}."
    else
      redirect_to seleccion_empresa_path, alert: "No tiene acceso a esa empresa."
    end
  end
end
