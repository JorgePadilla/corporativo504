# Datos del emisor (Art. 10 num. 1) de la empresa activa: razón social, nombre comercial, RTN, dirección,
# teléfono y correo. Lo que falta para facturar lo dice invoicehn (Empresa::Administracion#faltantes_emisor).
class Admin::EmisorController < ApplicationController
  helper Admin::AyudantesDeVista
  before_action :cargar_empresa

  def show
    @faltantes = @empresa.faltantes_emisor
  end

  def edit; end

  def update
    if @empresa.update(params.expect(empresa: Empresa::Administracion::CAMPOS_EMISOR))
      redirect_to admin_emisor_path, notice: "Datos del emisor actualizados."
    else
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @empresa.errors.add(:rtn, :taken)
    render :edit, status: :unprocessable_content
  end

  private
    def cargar_empresa
      @empresa = Current.empresa
      authorize @empresa, (action_name == "show" ? :show? : :update?)
    end
end
