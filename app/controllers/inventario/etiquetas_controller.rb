# Etiquetas para pegar en los productos (prospecto llantera): QR o Code 128 según la empresa, con el código del
# producto. Se imprimen con window.print() en la impresora de etiquetas, como la factura de 80 mm.
#   producto: N etiquetas de un producto (?cantidad=8&precio=1&proveedor_id=3&costo=1&tamano=100x150)
#   compra:   las de lo que entró en una compra (una por unidad en UND, una por línea en LB), editables por producto;
#             el proveedor es el de la compra (compras.proveedor_id), si tiene
#
# El símbolo guarda solo productos.codigo. El texto agrega la medida, "USADA", el código del proveedor y, si se pide y la
# empresa tiene clave, el costo promedio cifrado (Empresa#costo_en_clave). El costo nunca va dentro del QR.
module Inventario
  class EtiquetasController < BaseController
    MAXIMO_POR_PRODUCTO = 200
    MAXIMO_TOTAL = 500

    layout "etiquetas"

    def producto
      authorize :etiqueta, :imprimir?
      @producto = Producto.find(params[:producto_id])
      @cantidades = { @producto => cantidad(params[:cantidad], 1) }
      @proveedores = Proveedor.activos.por_nombre.to_a
      # Solo proveedores activos de la empresa (acts_as_tenant): un id de otra empresa no se encuentra y se ignora.
      @proveedor = @proveedores.find { |proveedor| proveedor.id.to_s == params[:proveedor_id] } if params[:proveedor_id].is_a?(String)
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
      @proveedor = @compra.proveedor_registrado
      preparar
    end

    private
      # ?cantidad=abc, 0 o negativo => 1 (o 0 en una compra: no imprimir ese producto); más de 200 => 200.
      def cantidad(texto, sugerida)
        valor = texto.nil? ? sugerida : texto.to_s.to_i
        valor.clamp(@compra ? 0 : 1, MAXIMO_POR_PRODUCTO)
      end

      def con_precio? = params.key?(:precio) ? params[:precio] == "1" : true

      # El costo cifrado: apagado por defecto, solo si la empresa tiene clave y quien imprime puede ver costos.
      def con_costo? = @puede_costo && params[:costo] == "1"

      def preparar
        @empresa = Current.empresa
        @tamano = Etiquetas::Tamano.escoger(params[:tamano], @empresa)
        @con_precio = con_precio?
        @puede_costo = @empresa.clave_costo.present? && policy(Producto).ver_costos?
        @con_costo = con_costo?
        @total = @cantidades.values.sum
        @excedido = @total > MAXIMO_TOTAL
        @simbolos = @cantidades.keys.to_h { |producto| [ producto, helpers.etiqueta_simbolo(@empresa, producto.codigo) ] }
        @claves = @cantidades.keys.to_h { |producto| [ producto, (helpers.etiqueta_costo(@empresa, producto) if @con_costo) ] }
      end
  end
end
