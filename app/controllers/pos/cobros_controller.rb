# COBRAR: POST /pos/cajas/:caja_id/cobros → Ventas::Cobrar. Precios del catálogo (nunca de la pantalla),
# cantidades con Cantidad.parse y montos con Pos::Monto (sobre Dinero.parse). Un token de cobro por carga de la
# pantalla: un segundo envío con el mismo token muestra la misma venta (no cobra dos veces). Bien → 303 a la pantalla con el panel "Venta lista";
# rechazo → la misma pantalla (422) con el aviso y el carrito tal como estaba.
class Pos::CobrosController < Pos::BaseController
  before_action :cargar_caja

  def create
    autorizar_venta
    @sesion = @caja.sesion_abierta
    if @sesion.nil?
      return redirect_to pos_venta_path(@caja), alert: "#{@caja.nombre} ya no tiene un turno abierto."
    end

    autorizar_venta(:create?)
    authorize Pago, :create?
    authorize Cliente, :create?

    resultado = Ventas::Cobrar.new(sesion_caja: @sesion, usuario: Current.usuario).cobrar!(**datos_del_cobro)
    redirect_to pos_venta_path(@caja, venta: resultado.factura.id), status: :see_other
  rescue Ventas::Error, Facturacion::Error => error
    flash.now[:alert] = error.message
    preparar_pantalla(lineas: lineas_para_reponer, datos: datos_para_reponer)
    render "pos/ventas/show", status: :unprocessable_entity
  end

  private
    def parametros_de_lineas
      lineas = params[:lineas]
      lineas = lineas.values if lineas.respond_to?(:values) && !lineas.is_a?(Array)
      Array(lineas).select { |l| l.respond_to?(:permit) }.map { |l| l.permit(:producto_id, :cantidad, :descuento) }
    end

    def productos_de(lineas)
      @productos_de ||= Producto.where(id: lineas.map { |l| l[:producto_id] }).index_by(&:id)
    end

    def datos_del_cobro
      lineas = parametros_de_lineas
      productos = productos_de(lineas)
      {
        lineas: lineas.map do |linea|
          producto = productos[linea[:producto_id].to_i] or raise Ventas::Error, "Un producto de la venta ya no existe: quítelo y cobre de nuevo."
          { producto: producto, cantidad_milesimas: cantidad(linea[:cantidad], producto),
            descuento_centavos: Pos::Monto.centavos(linea[:descuento], campo: "El descuento de #{producto.nombre}") || 0 }
        end,
        forma: texto_param(:forma).to_s,
        cliente_documento: texto_param(:cliente_documento), cliente_nombre: texto_param(:cliente_nombre),
        efectivo_recibido_centavos: (Pos::Monto.centavos(texto_param(:efectivo_recibido), campo: "El efectivo recibido") if texto_param(:forma) == "efectivo"),
        referencia: texto_param(:referencia),
        token_cobro: (texto_param(:token_cobro) if texto_param(:token_cobro).to_s.match?(Pago::FORMATO_TOKEN_COBRO)),
        serie_vista: (Integer(texto_param(:serie_vista), 10) if texto_param(:serie_vista).to_s.match?(/\A\d+\z/))
      }
    end

    def cantidad(texto, producto)
      Cantidad.parse(texto.to_s) || raise(Ventas::Error, "Escriba la cantidad de #{producto.nombre}.")
    rescue ArgumentError => error
      raise Ventas::Error, "#{producto.nombre}: #{error.message}"
    end

    # El carrito tal como lo mandó la pantalla (los textos sin interpretar: el cajero los corrige).
    def lineas_para_reponer
      lineas = parametros_de_lineas
      productos = productos_de(lineas)
      lineas.filter_map do |linea|
        producto = productos[linea[:producto_id].to_i]
        producto && helpers.linea_de_carrito(producto, cantidad: linea[:cantidad].to_s, descuento: linea[:descuento].to_s)
      end
    end

    def datos_para_reponer
      params.permit(:forma, :cliente_documento, :cliente_nombre, :efectivo_recibido, :referencia).to_h.symbolize_keys
    end
end
