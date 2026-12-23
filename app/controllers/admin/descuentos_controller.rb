# Límite de descuento de la empresa activa (docs/DECISIONES.md, 22 de diciembre de 2026): % de la ganancia de cada
# línea que cualquiera que vende puede descontar sin autorización (Ventas::LimiteDescuento). Vacío = regla apagada.
# Solo admin (configurar_empresa), como el emisor y las etiquetas.
class Admin::DescuentosController < ApplicationController
  helper Admin::AyudantesDeVista
  before_action :cargar_empresa

  def show; end

  def update
    if @empresa.update(params.expect(empresa: Empresa::Administracion::CAMPOS_DESCUENTOS))
      aviso = @empresa.descuento_libre_pct.nil? ? "Límite de descuento apagado." : "Límite de descuento guardado."
      redirect_to admin_descuentos_path, notice: aviso
    else
      render :show, status: :unprocessable_content
    end
  end

  private
    def cargar_empresa
      @empresa = Current.empresa
      authorize @empresa, (action_name == "show" ? :show? : :update?)
      @autorizadores = Membresia.activas.includes(:usuario)
                                .where(empresa_id: @empresa.id, rol: Permisos::MATRIZ[:autorizar_descuentos])
                                .select { |m| m.usuario.activo? }.sort_by { |m| m.usuario.nombre }
      @tiendas = Tienda.where(id: @autorizadores.filter_map(&:tienda_id)).index_by(&:id)
    end
end
