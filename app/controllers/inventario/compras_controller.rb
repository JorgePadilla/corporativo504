# Compras: entrada con costo unitario y proveedor (texto). Actualiza el costo promedio (lo hace el kardex).
# Permiso: registrar_compras (admin y bodeguero).
module Inventario
  class ComprasController < BaseController
    CAMPOS = %i[ bodega_id producto_id cantidad costo proveedor referencia nota ].freeze

    def new
      authorize MovimientoInventario, :compra?
      @compra = formulario(producto_id: params[:producto_id], bodega_id: params[:bodega_id])
    end

    def create
      authorize MovimientoInventario, :compra?
      @compra = formulario(**formulario_params(:inventario_compra, *CAMPOS))
      if @compra.guardar
        producto = @compra.producto
        redirect_to inventario_producto_kardex_path(producto, bodega_id: @compra.bodega.id),
                    notice: "Compra registrada: #{Cantidad.formatear(@compra.cantidad_milesimas, unidad: producto.unidad)} de " \
                            "#{producto.nombre} en #{@compra.bodega.nombre}. Costo promedio: " \
                            "#{Dinero.lempiras(producto.reload.costo_centavos)}."
      else
        render :new, status: :unprocessable_entity
      end
    end

    private
      def formulario(**atributos) = Inventario::Compra.new(bodegas: policy_scope(Bodega), usuario: Current.usuario, **atributos)
  end
end
