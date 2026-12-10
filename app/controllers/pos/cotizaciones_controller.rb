# Cotizaciones / proformas del frente pos:
#   - create: POST /pos/cajas/:caja_id/cotizaciones (guarda desde el carrito de caja sin consumir CAI ni mover stock)
#   - index:  GET /pos/cotizaciones (listado con filtros de vigencia, estado, tienda y búsqueda)
#   - show:   GET /pos/cotizaciones/:id (.html y .pdf tamaño carta para clientes mayoristas)
#   - imprimir: GET /pos/cotizaciones/:id/imprimir (térmico de 80 mm con leyenda SIN VALIDEZ FISCAL)
#   - cancelar: POST /pos/cotizaciones/:id/cancelar
class Pos::CotizacionesController < Pos::BaseController
  LIMITE = 200

  permitir_formatos :pdf

  before_action :cargar_caja, only: :create
  before_action :cargar_cotizacion, only: %i[show imprimir cancelar]

  def index
    authorize Cotizacion
    @filtros = Pos::FiltroCotizaciones.new(params, tiendas: Current.tiendas_permitidas)
    cotizaciones = @filtros.aplicar(policy_scope(Cotizacion))
    @total_encontradas = cotizaciones.count
    @cotizaciones = cotizaciones.includes(:tienda, :usuario, :factura).recientes.limit(LIMITE)
    @cajas_por_tienda = cajas_abiertas_por_tienda
  end

  def show
    authorize @cotizacion
    respond_to do |format|
      format.html do
        @items = @cotizacion.items.includes(:producto).order(:id)
        @cajas_disponibles = cajas_abiertas_por_tienda.fetch(@cotizacion.tienda_id, [])
      end
      format.pdf do
        pdf = Pos::CotizacionPdf.new(@cotizacion)
        send_data pdf.render, filename: pdf.nombre_archivo, type: "application/pdf", disposition: "inline"
      end
    end
  end

  def create
    autorizar_venta
    @sesion = @caja.sesion_abierta
    if @sesion.nil?
      return redirect_to pos_venta_path(@caja), alert: "#{@caja.nombre} ya no tiene un turno abierto."
    end

    authorize Cotizacion, :create?
    authorize Cliente, :create?

    cotizacion = Cotizacion.registrar!(
      tienda: @caja.tienda,
      caja: @caja,
      usuario: Current.usuario,
      lineas: lineas_del_carrito!(verbo: "la cotización"),
      cliente_documento: documento_del_cliente!,
      cliente_nombre: texto_param(:cliente_nombre),
      dias_vigencia: texto_param(:dias_vigencia),
      notas: texto_param(:notas_cotizacion)
    )
    redirect_to pos_venta_path(@caja, cotizacion_lista: cotizacion.id), status: :see_other
  rescue Ventas::Error => error
    flash.now[:alert] = error.message
    preparar_pantalla(
      lineas: lineas_para_reponer,
      datos: datos_para_reponer,
      cotizacion: buscar_cotizacion_autorizada(texto_param(:cotizacion_id))
    )
    render "pos/ventas/show", status: :unprocessable_entity
  end

  def imprimir
    authorize @cotizacion, :imprimir?
    @items = @cotizacion.items.order(:id)
    @autoimprimir = params[:imprimir] != "0"
    @volver = volver_de_impresion
    render layout: "print"
  end

  def cancelar
    authorize @cotizacion, :cancelar?
    @cotizacion.cancelar!
    redirect_to pos_cotizacion_path(@cotizacion), notice: "La cotización #{@cotizacion.referencia} fue cancelada.", status: :see_other
  rescue Ventas::Error => error
    redirect_to pos_cotizacion_path(@cotizacion), alert: error.message, status: :see_other
  end

  private
    def cargar_cotizacion
      @cotizacion = Cotizacion.includes(:tienda, :caja, :usuario, :factura).find(params[:id])
    end

    def volver_de_impresion
      if params[:desde] == "pos" && @cotizacion.caja
        pos_venta_path(@cotizacion.caja)
      else
        pos_cotizacion_path(@cotizacion)
      end
    end

    # Cajas con sesión abierta en las que el usuario actual puede cobrar (para el botón "Cargar en caja / Facturar").
    def cajas_abiertas_por_tienda
      cajas = Caja.activas.where(tienda_id: Current.tiendas_permitidas.select(:id)).order(:punto_emision).to_a
      return {} if cajas.empty?

      sesiones = SesionCaja.abierta.where(caja_id: cajas.map(&:id)).index_by(&:caja_id)
      cajas.select do |caja|
        sesion = sesiones[caja.id]
        sesion.present? && Pos::VentaPolicy.new(Current.membresia, caja).vender_con_turno?(sesion)
      end.group_by(&:tienda_id)
    end
end
