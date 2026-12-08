# Configuración de las etiquetas de productos de la empresa activa: QR (pistola 2D) o Code 128 (pistolas 1D viejas),
# el tamaño del rollo y la clave del costo. Solo admin (configurar_empresa), como los datos del emisor.
class Admin::EtiquetasController < ApplicationController
  helper Admin::AyudantesDeVista
  before_action :cargar_empresa

  def show; end

  def update
    if @empresa.update(params.expect(empresa: Empresa::Administracion::CAMPOS_ETIQUETAS))
      redirect_to admin_etiquetas_path, notice: "Configuración de etiquetas guardada."
    else
      render :show, status: :unprocessable_content
    end
  end

  private
    def cargar_empresa
      @empresa = Current.empresa
      authorize @empresa, (action_name == "show" ? :show? : :update?)
      # Ejemplo: un producto con medida si hay (llantera), si no el primero del catálogo.
      @ejemplo = Producto.activos.con_stock.where.not(medida: nil).ordenados.first || Producto.activos.con_stock.ordenados.first ||
                 Producto.new(codigo: "LL2055516MI", nombre: "Llanta Michelin Primacy (ejemplo)", medida: "205/55R16",
                              precio_centavos: 245_000, costo_centavos: 175_000)
    end
end
