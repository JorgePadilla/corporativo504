# Convierte un Recibo pendiente en su Factura (01) con CAI (docs/DECISIONES.md, 22 de diciembre de 2026):
#
#   resultado = Ventas::FacturarRecibo.new(recibo:, sesion_caja:, usuario:).facturar!(
#     cliente_documento: "08019005123499", cliente_nombre: "Distribuidora, S.A."  # opcionales: si no, los del recibo
#   )
#   resultado.factura / .repetida?
#
# - Un recibo = una factura, con EXACTAMENTE sus líneas: descripción, cantidad, precio, descuento, tarifa de ISV y
#   costo guardados al cobrar el recibo (no el catálogo de hoy). La emite Facturacion::Emision en `sesion_caja`, que
#   debe estar abierta y ser de una caja de la tienda del recibo (su CAI, su serie: CAI vencido o agotado → el error
#   de siempre). El cliente puede ponerse ahora (RTN, o nombre e identidad sobre L 10,000: Art. 11, lo revisa la
#   emisión); si no, va el del recibo.
# - No mueve kardex (la mercadería salió con el recibo) ni cobra otra vez: la factura lleva un pago con la forma del
#   recibo (para los reportes fiscales por forma de pago) que el cuadre de caja NO cuenta (v_cierre_sesion lo excluye:
#   ese dinero ya está en el turno del recibo). La factura cuenta en los reportes del SAR en la fecha en que se emite.
# - Si el recibo llevaba un descuento autorizado, la factura queda con su AutorizacionDescuento (quién autorizó y el %).
# - Doble clic: dentro de la transacción se relee el recibo; si ya está facturado se devuelve su factura
#   (repetida? = true). El índice único recibos.factura_id es el respaldo.
# - Todo o nada: Ventas::Error o Facturacion::Error sin factura ni número consumido.
class Ventas::FacturarRecibo
  Resultado = Data.define(:factura, :repetida) do
    def repetida? = repetida
  end

  attr_reader :recibo, :sesion_caja, :usuario

  def initialize(recibo:, sesion_caja:, usuario:)
    @recibo = recibo
    @sesion_caja = sesion_caja
    @usuario = usuario
  end

  def facturar!(cliente_documento: nil, cliente_nombre: nil)
    ActsAsTenant.with_tenant(recibo.empresa) do
      verificar_sesion!
      Recibo.transaction do
        recibo.reload
        next Resultado.new(factura: recibo.factura, repetida: true) if recibo.estado_facturado?
        raise Ventas::Error, "El recibo #{recibo.referencia} está anulado: no se puede facturar." if recibo.estado_anulado?

        factura = emitir!(cliente_documento, cliente_nombre)
        unless factura.total_centavos == recibo.total_centavos
          raise Ventas::Error, "La factura (#{Dinero.lempiras(factura.total_centavos)}) no cuadra con el recibo " \
                               "(#{Dinero.lempiras(recibo.total_centavos)}): no se facturó."
        end

        # recibo: permanente (recibos.factura_id se limpia si se anula la factura): la contabilidad sabe así que esta
        # factura no trajo dinero nuevo.
        Pago.create!(factura: factura, recibo: recibo, forma: recibo.forma, monto_centavos: factura.total_centavos,
                     efectivo_recibido_centavos: (factura.total_centavos if recibo.forma_efectivo?),
                     vuelto_centavos: (0 if recibo.forma_efectivo?), referencia: "Recibo #{recibo.referencia}")
        recibo.facturar!(factura)
        if recibo.descuento_autorizado_por_id
          AutorizacionDescuento.create!(factura: factura, autorizado_por_id: recibo.descuento_autorizado_por_id,
                                        usuario_id: recibo.usuario_id, porcentaje: recibo.descuento_porcentaje)
        end
        Resultado.new(factura: factura, repetida: false)
      end
    end
  rescue ActiveRecord::RecordNotUnique
    # Otro envío facturó el recibo primero.
    actual = Recibo.find(recibo.id)
    raise unless actual.estado_facturado?

    Resultado.new(factura: actual.factura, repetida: true)
  rescue ActiveRecord::RecordInvalid => error
    raise Ventas::Error, "No se pudo facturar el recibo #{recibo.referencia}: #{error.record.errors.full_messages.to_sentence}"
  end

  private
    def verificar_sesion!
      unless sesion_caja.is_a?(SesionCaja) && sesion_caja.empresa_id == recibo.empresa_id
        raise Ventas::Error, "Escoja una caja de esta empresa para facturar el recibo."
      end
      raise Ventas::Error, "#{sesion_caja.caja.nombre} ya no tiene un turno abierto." unless sesion_caja.abierta?
      return if sesion_caja.caja.tienda_id == recibo.tienda_id

      raise Ventas::Error, "El recibo #{recibo.referencia} es de #{recibo.tienda.nombre}: factúrelo en una caja de esa tienda."
    end

    def emitir!(documento, nombre)
      cliente, identidad = adquirente(documento, nombre)
      lineas = recibo.items.includes(:producto).order(:id).map do |item|
        { producto: item.producto, cantidad_milesimas: item.cantidad_milesimas, precio_unit_centavos: item.precio_unit_centavos,
          descuento_centavos: item.descuento_centavos, costo_unit_centavos: item.costo_unit_centavos,
          descripcion: item.descripcion, tipo_isv: item.tipo_isv }
      end
      Facturacion::Emision.new(sesion_caja: sesion_caja, usuario: usuario).emitir!(
        tipo: :factura, lineas: lineas, cliente: cliente, cliente_identidad: identidad
      )
    end

    # El cliente que escribe quien factura; si no escribe nada, el del recibo.
    def adquirente(documento, nombre)
      documento = documento.to_s.strip.presence
      nombre = nombre.to_s.strip.presence
      if documento.nil? && nombre.nil?
        documento = recibo.cliente_rtn || recibo.cliente_identidad
        nombre = recibo.cliente_nombre unless recibo.cliente_nombre == Invoicehn::Customer::CONSUMIDOR_FINAL_LEGEND
      end
      tipo, numero = Cliente.documento_de_venta(documento)
      case tipo
      when :rtn then [ Cliente.con_rtn!(numero, nombre: nombre), nil ]
      when :identidad then [ nil, { nombre: nombre, numero: numero } ]
      else [ nil, (nombre && { nombre: nombre, numero: nil }) ]
      end
    end
end
