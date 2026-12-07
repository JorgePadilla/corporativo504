# Traslados entre bodegas: par salida/entrada con la misma referencia. Permiso: trasladar_inventario.
module Inventario
  class TrasladosController < BaseController
    CAMPOS = %i[ bodega_origen_id bodega_destino_id producto_id cantidad nota ].freeze

    def new
      authorize MovimientoInventario, :traslado?
      @traslado = formulario(producto_id: params[:producto_id], bodega_origen_id: params[:bodega_id])
    end

    def create
      authorize MovimientoInventario, :traslado?
      @traslado = formulario(**formulario_params(:inventario_traslado, *CAMPOS))
      if @traslado.guardar
        producto = @traslado.producto
        redirect_to inventario_producto_kardex_path(producto),
                    notice: "Traslado #{@traslado.referencia}: " \
                            "#{Cantidad.formatear(@traslado.cantidad_milesimas, unidad: producto.unidad)} de " \
                            "#{producto.nombre} de #{@traslado.origen.nombre} a #{@traslado.destino.nombre}."
      else
        render :new, status: :unprocessable_entity
      end
    end

    private
      def formulario(**atributos) = Inventario::Traslado.new(bodegas: policy_scope(Bodega), usuario: Current.usuario, **atributos)
  end
end
