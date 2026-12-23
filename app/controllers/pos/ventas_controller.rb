# Pantalla de venta de una caja: pos_venta_path(caja) → GET /pos/cajas/:caja_id (ruta congelada).
# Sin sesión abierta manda a abrir la caja (caja_abrir_path del frente caja, si ya existe).
# Después de cobrar, ?venta=<id> abre el panel "Venta lista" de esa factura.
# Después de cotizar, ?cotizacion_lista=<id> abre el panel "Cotización lista".
# Después de cobrar con recibo sin CAI, ?recibo_listo=<id> abre el panel "Recibo cobrado".
# Con ?cotizacion=<id> precarga una cotización abierta en el carrito para cobrarla y facturarla.
class Pos::VentasController < Pos::BaseController
  before_action :cargar_caja

  def show
    autorizar_venta
    @sesion = @caja.sesion_abierta
    return caja_cerrada if @sesion.nil?

    cotizacion = cotizacion_para_precargar(texto_param(:cotizacion))
    if cotizacion
      precarga = cotizacion.precarga_para_caja
      lineas = precarga.lineas.map do |item|
        helpers.linea_de_carrito(item.producto, cantidad: item.cantidad_texto, descuento: item.descuento_texto)
      end
      flash.now[:notice] = precarga.avisos.join(" ") if precarga.avisos.any?
      preparar_pantalla(lineas: lineas, datos: precarga.datos, cotizacion: cotizacion)
    else
      preparar_pantalla
    end

    @venta = venta_lista(texto_param(:venta))
    @cotizacion_lista = cotizacion_recien_creada(texto_param(:cotizacion_lista))
    @recibo_listo = recibo_recien_emitido(texto_param(:recibo_listo))
  end

  private
    def caja_cerrada
      if (ruta = ruta_abrir_caja(@caja))
        redirect_to ruta, alert: "#{@caja.nombre} está cerrada: ábrala para empezar a vender."
      else
        render :cerrada
      end
    end

    # La factura recién cobrada en esta caja (y que el usuario puede ver); otra cualquiera se ignora.
    def venta_lista(id)
      return if id.blank?

      factura = Factura.factura.where(sesion_caja_id: @caja.sesiones_caja.select(:id)).includes(:pagos, items: :producto).find_by(id: id)
      factura if factura && policy(factura).show?
    end

    def cotizacion_recien_creada(id)
      return if id.blank? || !id.match?(/\A\d+\z/)

      cotizacion = Cotizacion.where(caja_id: @caja.id).includes(:items, :tienda).find_by(id: id.to_i)
      cotizacion if cotizacion && policy(cotizacion).show?
    end

    def recibo_recien_emitido(id)
      return if id.blank? || !id.match?(/\A\d+\z/)

      recibo = Recibo.where(caja_id: @caja.id).find_by(id: id.to_i)
      recibo if recibo && policy(recibo).show?
    end

    def cotizacion_para_precargar(id)
      cotizacion = buscar_cotizacion_autorizada(id)
      return if cotizacion.nil?

      unless cotizacion.estado_abierta?
        flash.now[:alert] = "La cotización #{cotizacion.referencia} ya está #{cotizacion.estado} y no se puede cargar en caja."
        return
      end
      cotizacion
    end
end
