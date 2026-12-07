# Etiquetas para pegar en los productos (prospecto llantera): QR o Code 128 según la empresa, con el código del
# producto. Se imprimen con window.print() en la impresora de etiquetas, como la factura de 80 mm.
#   producto: N etiquetas de un producto (?cantidad=8&precio=1)
#   compra:   las de lo que entró en una compra (una por unidad en UND, una por línea en LB), editables por producto
module Inventario
  class EtiquetasController < BaseController
    MAXIMO_POR_PRODUCTO = 200
    MAXIMO_TOTAL = 500

    layout "etiquetas"

    def producto
      authorize :etiqueta, :imprimir?
      @producto = Producto.find(params[:producto_id])
      @cantidades = { @producto => cantidad(params[:cantidad], 1) }
      @con_precio = con_precio?
      preparar
    end

    def compra
      authorize :etiqueta, :imprimir?
      @compra = authorize policy_scope(::Compra).find(params[:compra_id]), :show?
      recibido = @compra.movimientos.includes(:producto).order(:id).group_by(&:producto)
      @cantidades = recibido.to_h do |producto, movimientos|
        milesimas = movimientos.sum(&:cantidad_milesimas)
        sugerida = producto.unidad == "UND" ? milesimas / Cantidad::ESCALA : 1
        [ producto, cantidad(params.dig(:cantidades, producto.id.to_s), sugerida) ]
      end
      @con_precio = con_precio?
      preparar
    end

    private
      # ?cantidad=abc, 0 o negativo => 1 (o 0 en una compra: no imprimir ese producto); más de 200 => 200.
      def cantidad(texto, sugerida)
        valor = texto.nil? ? sugerida : texto.to_s.to_i
        valor.clamp(@compra ? 0 : 1, MAXIMO_POR_PRODUCTO)
      end

      def con_precio? = params.key?(:precio) ? params[:precio] == "1" : true

      def preparar
        @empresa = Current.empresa
        @total = @cantidades.values.sum
        @excedido = @total > MAXIMO_TOTAL
        @simbolos = @cantidades.keys.to_h { |producto| [ producto, helpers.etiqueta_simbolo(@empresa, producto.codigo) ] }
      end
  end
end
