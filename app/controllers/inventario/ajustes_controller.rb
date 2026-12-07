# Ajustes de inventario con nota obligatoria (sumar o restar). Permiso: ajustar_inventario (admin y bodeguero).
# Si la existencia queda en negativo se registra igual y se avisa.
module Inventario
  class AjustesController < BaseController
    CAMPOS = %i[ bodega_id producto_id sentido cantidad nota ].freeze

    def new
      authorize MovimientoInventario, :ajuste?
      @ajuste = formulario(producto_id: params[:producto_id], bodega_id: params[:bodega_id], sentido: "restar")
    end

    def create
      authorize MovimientoInventario, :ajuste?
      @ajuste = formulario(**formulario_params(:inventario_ajuste, *CAMPOS))
      if @ajuste.guardar
        producto = @ajuste.producto
        existencia = @ajuste.resultado.existencia.cantidad_milesimas
        mensaje = "Ajuste registrado en #{@ajuste.bodega.nombre}. Existencia de #{producto.nombre}: " \
                  "#{Cantidad.formatear(existencia, unidad: producto.unidad)}."
        flash[:aviso] = "La existencia quedó en negativo; revise el conteo." if @ajuste.resultado.stock_negativo?
        redirect_to inventario_producto_kardex_path(producto, bodega_id: @ajuste.bodega.id), notice: mensaje
      else
        render :new, status: :unprocessable_entity
      end
    end

    private
      def formulario(**atributos) = Inventario::Ajuste.new(bodegas: policy_scope(Bodega), usuario: Current.usuario, **atributos)
  end
end
