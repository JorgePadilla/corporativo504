# Recibos sin CAI del frente pos (docs/DECISIONES.md, 22 de diciembre de 2026):
#   - create:   POST /pos/cajas/:caja_id/recibos (botón "Recibo (sin CAI)" del carrito: se cobra y descuenta stock)
#   - index:    GET /pos/recibos (filtros de fechas, tienda, estado y búsqueda)
#   - show:     GET /pos/recibos/:id (detalle, facturar y anular)
#   - imprimir: GET /pos/recibos/:id/imprimir (térmico de 80 mm con "RECIBO — NO ES FACTURA")
#   - facturar: POST /pos/recibos/:id/facturar (una factura con CAI en una caja abierta de la tienda del recibo)
#   - anular:   POST /pos/recibos/:id/anular (pendiente; admin o supervisor, con motivo)
# Precios del catálogo y montos como en COBRAR (Pos::CobrosController): un descuento que pasa del límite vuelve a la
# pantalla y pide quién autoriza y su PIN.
class Pos::RecibosController < Pos::BaseController
  LIMITE = 200

  before_action :cargar_caja, only: :create
  before_action :cargar_recibo, only: %i[show imprimir facturar anular]

  def index
    authorize Recibo
    @filtros = Pos::FiltroRecibos.new(params, tiendas: Current.tiendas_permitidas)
    recibos = @filtros.aplicar(policy_scope(Recibo))
    @total_encontrados = recibos.count
    @recibos = recibos.includes(:tienda, :usuario, :factura).recientes.limit(LIMITE)
  end

  def show
    authorize @recibo
    @items = @recibo.items.order(:id)
    @sesiones_para_facturar = sesiones_para_facturar
  end

  def create
    autorizar_venta
    @sesion = @caja.sesion_abierta
    if @sesion.nil?
      return redirect_to pos_venta_path(@caja), alert: "#{@caja.nombre} ya no tiene un turno abierto."
    end

    autorizar_venta(:create?)
    authorize Recibo, :create?
    authorize Cliente, :create?

    resultado = Ventas::EmitirRecibo.new(sesion_caja: @sesion, usuario: Current.usuario).emitir!(
      lineas: lineas_del_carrito!(verbo: "la venta"),
      forma: texto_param(:forma).to_s,
      cliente_documento: documento_del_cliente!,
      cliente_nombre: texto_param(:cliente_nombre),
      efectivo_recibido_centavos: (Pos::Monto.centavos(texto_param(:efectivo_recibido), campo: "El efectivo recibido") if texto_param(:forma) == "efectivo"),
      referencia: texto_param(:referencia),
      token_cobro: (texto_param(:token_cobro) if texto_param(:token_cobro).to_s.match?(Pago::FORMATO_TOKEN_COBRO)),
      autorizador: autorizador_del_cobro,
      pin: texto_param(:pin)
    )
    redirect_to pos_venta_path(@caja, recibo_listo: resultado.recibo.id), status: :see_other
  rescue Ventas::Error => error
    flash.now[:alert] = error.message
    if error.is_a?(Ventas::DescuentoRequiereAutorizacion)
      @descuento_por_autorizar = error
      @autorizadores = autorizadores_de_descuento
    end
    preparar_pantalla(lineas: lineas_para_reponer, datos: datos_para_reponer)
    render "pos/ventas/show", status: :unprocessable_entity
  end

  def imprimir
    authorize @recibo, :imprimir?
    @items = @recibo.items.order(:id)
    @autoimprimir = params[:imprimir] != "0"
    @volver = params[:desde] == "pos" ? pos_venta_path(@recibo.caja) : pos_recibo_path(@recibo)
    render layout: "print"
  end

  def facturar
    authorize @recibo, :facturar?
    sesion = sesiones_para_facturar.find { |s| s.id.to_s == texto_param(:sesion_caja_id).to_s }
    if sesion.nil?
      return redirect_to pos_recibo_path(@recibo), alert: "Escoja una caja abierta de #{@recibo.tienda.nombre} para facturar el recibo.",
                                                   status: :see_other
    end
    authorize Cliente, :create?

    resultado = Ventas::FacturarRecibo.new(recibo: @recibo, sesion_caja: sesion, usuario: Current.usuario)
                                      .facturar!(cliente_documento: texto_param(:cliente_documento), cliente_nombre: texto_param(:cliente_nombre))
    redirect_to pos_recibo_path(@recibo), notice: "El recibo #{@recibo.referencia} quedó facturado con la factura #{resultado.factura.numero}.",
                                          status: :see_other
  rescue Ventas::Error, Facturacion::Error => error
    redirect_to pos_recibo_path(@recibo), alert: error.message, status: :see_other
  end

  def anular
    authorize @recibo, :anular?
    @recibo.anular!(usuario: Current.usuario, motivo: texto_param(:motivo))
    redirect_to pos_recibo_path(@recibo), notice: "El recibo #{@recibo.referencia} quedó anulado y el inventario volvió a la bodega.",
                                          status: :see_other
  rescue Ventas::Error => error
    redirect_to pos_recibo_path(@recibo), alert: error.message, status: :see_other
  end

  private
    def cargar_recibo
      @recibo = Recibo.includes(:tienda, :caja, :usuario, :factura, :descuento_autorizado_por, :anulado_por).find(params[:id])
    end

    # Turnos abiertos de cajas de la tienda del recibo en los que el usuario puede facturar (el suyo, o cualquiera de la
    # tienda si es admin o supervisor), como "Cargar en caja" de las cotizaciones.
    def sesiones_para_facturar
      @sesiones_para_facturar ||= begin
        cajas = Caja.activas.where(tienda_id: @recibo.tienda_id).order(:punto_emision).to_a
        sesiones = SesionCaja.abierta.where(caja_id: cajas.map(&:id)).includes(:caja).to_a
        sesiones.select { |sesion| Pos::VentaPolicy.new(Current.membresia, sesion.caja).vender_con_turno?(sesion) }
      end
    end
end
