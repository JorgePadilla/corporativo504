# Órdenes de consumo interno (clínica): los insumos que se gastan atendiendo (guantes, mascarillas, resina) se
# ingresan una vez y se rebajan todos juntos. Permiso: registrar_consumo (admin y bodeguero) con el módulo inventario.
# Listado y detalle limitados a las bodegas de la membresía (OrdenConsumoPolicy::Scope).
module Inventario
  class ConsumosController < BaseController
    FORMATO_TOKEN = /\A[A-Za-z0-9_-]{16,64}\z/
    TOKENS_RECORDADOS = 10
    MAXIMO_AVISOS = 5

    def index
      authorize OrdenConsumo
      @bodegas = bodegas_permitidas.to_a
      @bodega = @bodegas.find { |bodega| bodega.id.to_s == params[:bodega_id].to_s }
      @rango, @periodo = periodo
      ordenes = policy_scope(OrdenConsumo).where(created_at: @rango)
      ordenes = ordenes.where(bodega: @bodega) if @bodega
      @costo_periodo = OrdenConsumo.centavos_de(
        MovimientoInventario.where(orden_consumo_id: ordenes.select(:id))
                            .pluck(:cantidad_milesimas, :costo_unit_centavos).sum { |cantidad, costo| cantidad.abs * costo }
      )
      @ordenes = paginar(ordenes.recientes).includes(:bodega, :usuario).to_a
      @resumen = OrdenConsumo.resumen_de_costos(@ordenes)
    end

    def show
      authorize OrdenConsumo, :show? # antes de buscar: sin permiso es 403 exista o no la orden
      @orden = policy_scope(OrdenConsumo).includes(:bodega, :usuario).find(params[:id])
      @movimientos = @orden.movimientos.includes(:producto).order(:id).to_a
      @costo_total = OrdenConsumo.centavos_de(@movimientos.sum { |movimiento| movimiento.cantidad_milesimas.abs * movimiento.costo_unit_centavos })
      @existencias = Existencia.where(bodega: @orden.bodega, producto_id: @movimientos.map(&:producto_id))
                               .pluck(:producto_id, :cantidad_milesimas).to_h
    end

    def new
      authorize MovimientoInventario, :consumo?
      @consumo = formulario(bodega_id: params[:bodega_id].to_s.presence || una_sola_bodega&.id&.to_s)
      @token = SecureRandom.urlsafe_base64(24)
    end

    def create
      authorize MovimientoInventario, :consumo?
      encabezado, lineas = consumo_params
      @token = encabezado.delete(:token).to_s
      @consumo = formulario(**encabezado, lineas: lineas)
      return orden_ya_registrada(@token) if ya_registrada?(@token)

      if @consumo.guardar
        recordar_token(@token, @consumo.orden)
        orden = @consumo.orden
        flash[:aviso] = aviso_de_stock(@consumo.avisos_de_stock)
        redirect_to inventario_consumo_path(orden),
                    notice: "Orden de consumo #{orden.referencia} registrada en #{orden.bodega.nombre}: " \
                            "#{helpers.pluralize(@consumo.resultados.size, "producto", plural: "productos")} rebajados."
      else
        @token = SecureRandom.urlsafe_base64(24) unless @token.match?(FORMATO_TOKEN)
        render :new, status: :unprocessable_entity
      end
    end

    private
      def formulario(**atributos)
        Inventario::Consumo.new(bodegas: policy_scope(Bodega), usuario: Current.usuario, **atributos)
      end

      def una_sola_bodega
        activas = policy_scope(Bodega).activas.limit(2).to_a
        activas.first if activas.size == 1
      end

      # inventario_consumo[bodega_id], [nota], [token] y [lineas][<índice>][producto_id|cantidad]. El índice es libre
      # (el Stimulus inventario--lineas usa Date.now). Cualquier otra forma (lineas=x, lineas[]=x, lineas[0]=x,
      # un campo como lista) responde 400, como params.expect.
      def consumo_params
        datos = params.expect(inventario_consumo: [ :bodega_id, :nota, :token ])
        crudo = params[:inventario_consumo]
        filas = crudo.key?(:lineas) ? crudo[:lineas] : []
        filas = filas.values if filas.is_a?(ActionController::Parameters)
        raise ActionController::BadRequest, "lineas" unless filas.is_a?(Array)

        lineas = filas.map do |fila|
          raise ActionController::BadRequest, "lineas" unless fila.is_a?(ActionController::Parameters)

          valores = fila.permit(:producto_id, :cantidad).to_h.symbolize_keys
          raise ActionController::BadRequest, "lineas" unless fila.keys.all? { |clave| %w[producto_id cantidad].include?(clave) } &&
                                                              valores.size == fila.keys.size
          valores
        end
        [ datos.to_h.symbolize_keys, lineas ]
      end

      # Doble envío: el formulario lleva un token por carga. Si ese token ya registró una orden y lo enviado es lo mismo
      # (bodega, motivo y líneas), se muestra esa orden en vez de crear otra. Si es distinto (la persona volvió atrás y
      # cambió los insumos), no se pierde: vuelve el formulario con sus filas, un token nuevo y el aviso.
      def ya_registrada?(token) = token.match?(FORMATO_TOKEN) && tokens_registrados.key?(token)

      def orden_ya_registrada(token)
        orden = policy_scope(OrdenConsumo).includes(:movimientos).find_by(id: tokens_registrados[token])
        if orden && @consumo.misma_orden?(orden)
          return redirect_to(inventario_consumo_path(orden), notice: "La orden #{orden.referencia} ya estaba registrada; no se duplicó.")
        end

        @consumo.errors.add(:base, "Este formulario ya registró #{orden ? "la orden #{orden.referencia}" : "una orden"}. " \
                                   "Lo que envió ahora es distinto: revíselo y vuelva a registrar si es otra orden.")
        @token = SecureRandom.urlsafe_base64(24)
        render :new, status: :unprocessable_entity
      end

      def recordar_token(token, orden)
        return unless token.match?(FORMATO_TOKEN)

        session[:consumos_registrados] = tokens_registrados.merge(token => orden.id).to_a.last(TOKENS_RECORDADOS).to_h
      end

      def tokens_registrados
        guardados = session[:consumos_registrados]
        guardados.is_a?(Hash) ? guardados : {}
      end

      # El flash viaja en la cookie de sesión: se nombran hasta MAXIMO_AVISOS productos y el resto se cuenta.
      def aviso_de_stock(avisos)
        return if avisos.empty?

        nombres = avisos.first(MAXIMO_AVISOS).map do |aviso|
          detalle = if aviso.negativo? then "en negativo" elsif aviso.estado == :agotado then "agotado" else "bajo el mínimo" end
          "#{aviso.producto.nombre} (#{Cantidad.formatear(aviso.cantidad_milesimas, unidad: aviso.producto.unidad)}, #{detalle})"
        end
        resto = avisos.size - MAXIMO_AVISOS
        nombres << "y #{helpers.pluralize(resto, "producto más", plural: "productos más")}" if resto.positive?
        "Revise el stock: #{nombres.to_sentence(words_connector: '; ', two_words_connector: '; ', last_word_connector: '; ')}."
      end

      # ?mes=2026-12 o ?desde=2026-12-01&hasta=2026-12-15 (fechas de Honduras). Sin filtro: el mes actual.
      def periodo
        desde = fecha(params[:desde])
        hasta = fecha(params[:hasta])
        if desde || hasta
          desde ||= hasta
          hasta ||= desde
          desde, hasta = hasta, desde if desde > hasta
          [ Reportes::Periodo.dia(desde).begin...Reportes::Periodo.dia(hasta).end, { desde: desde, hasta: hasta } ]
        else
          mes = mes_pedido || Reportes::Periodo.hoy.beginning_of_month
          [ Reportes::Periodo.mes(mes), { mes: mes } ]
        end
      end

      def mes_pedido
        texto = params[:mes].to_s
        return unless texto.match?(/\A\d{4}-\d{2}\z/)

        Date.new(texto[0, 4].to_i, texto[5, 2].to_i, 1)
      rescue Date::Error
        nil
      end

      def fecha(texto)
        texto = texto.to_s
        Date.iso8601(texto) if texto.match?(/\A\d{4}-\d{2}-\d{2}\z/)
      rescue Date::Error
        nil
      end
  end
end
