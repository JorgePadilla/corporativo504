# COBRAR: POST /pos/cajas/:caja_id/cobros → Ventas::Cobrar. Precios del catálogo (nunca de la pantalla),
# cantidades con Cantidad.parse y montos con Pos::Monto (sobre Dinero.parse). Un token de cobro por carga de la
# pantalla: un segundo envío con el mismo token muestra la misma venta (no cobra dos veces). Si el carrito viene de
# una cotización abierta (`cotizacion_id`), la marca como `facturada` en la misma transacción.
# Un descuento que pasa del límite sin autorización (Ventas::LimiteDescuento) vuelve a la pantalla con el carrito
# y pide quién autoriza (`autoriza_id`) y su PIN (`pin`); Ventas::Cobrar revisa los dos.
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
    cotizacion = cotizacion_del_cobro!

    resultado = Ventas::Cobrar.new(sesion_caja: @sesion, usuario: Current.usuario)
                              .cobrar!(**datos_del_cobro(cotizacion))
    redirect_to pos_venta_path(@caja, venta: resultado.factura.id), status: :see_other
  rescue Ventas::Error, Facturacion::Error => error
    flash.now[:alert] = error.message
    if error.is_a?(Ventas::DescuentoRequiereAutorizacion)
      @descuento_por_autorizar = error
      @autorizadores = autorizadores_de_descuento
    end
    preparar_pantalla(lineas: lineas_para_reponer, datos: datos_para_reponer, cotizacion: @cotizacion_cobro)
    render "pos/ventas/show", status: :unprocessable_entity
  end

  private
    def cotizacion_del_cobro!
      id = texto_param(:cotizacion_id)
      return if id.blank?

      unless id.match?(/\A\d+\z/) && (@cotizacion_cobro = Cotizacion.find_by(id: id.to_i))
        raise Ventas::Error, "La cotización indicada no existe."
      end
      authorize @cotizacion_cobro, :show?
      @cotizacion_cobro
    end

    def datos_del_cobro(cotizacion)
      {
        lineas: lineas_del_carrito!(verbo: "la venta"),
        forma: texto_param(:forma).to_s,
        cliente_documento: documento_del_cliente!,
        cliente_nombre: texto_param(:cliente_nombre),
        efectivo_recibido_centavos: (Pos::Monto.centavos(texto_param(:efectivo_recibido), campo: "El efectivo recibido") if texto_param(:forma) == "efectivo"),
        referencia: texto_param(:referencia),
        token_cobro: (texto_param(:token_cobro) if texto_param(:token_cobro).to_s.match?(Pago::FORMATO_TOKEN_COBRO)),
        serie_vista: (Integer(texto_param(:serie_vista), 10) if texto_param(:serie_vista).to_s.match?(/\A\d+\z/)),
        cotizacion: cotizacion,
        autorizador: autorizador_del_cobro,
        pin: texto_param(:pin)
      }
    end

    # Quien autoriza el descuento: un usuario de esta empresa (Ventas::Cobrar revisa rol, tienda y PIN). Membresia no es
    # tenant: se busca por la empresa activa para que el id de un usuario de otra empresa no encuentre a nadie.
    def autorizador_del_cobro
      id = texto_param(:autoriza_id)
      return if id.blank? || !id.match?(/\A\d+\z/)

      Membresia.activas.where(empresa_id: Current.empresa.id).find_by(usuario_id: id.to_i)&.usuario
    end

    # Admins y supervisores activos de la empresa que pueden autorizar en esta tienda (menos quien cobra), con su PIN.
    def autorizadores_de_descuento
      Membresia.activas.includes(:usuario).where(empresa_id: Current.empresa.id, rol: Permisos::MATRIZ[:autorizar_descuentos])
               .where("membresias.tienda_id IS NULL OR membresias.tienda_id = ?", @caja.tienda_id)
               .map(&:usuario).select(&:activo?).reject { |u| u.id == Current.usuario.id }.sort_by(&:nombre)
    end
end
