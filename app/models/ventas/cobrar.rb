# Cobro de una venta en caja (docs/CONTRATOS.md, "Costuras entre frentes": pos → kardex y pagos).
# Todo o nada, en una sola transacción:
#   1. Facturacion::Emision#emitir! (fiscal): la Factura (01) con su número, CAI, items y `documento`.
#   2. El pago por el total de la factura (efectivo con recibido y vuelto).
#   3. Inventario::Kardex.registrar!(tipo: :venta) por línea, desde la bodega de la caja (stock negativo se
#      permite: el resultado lo avisa).
#
# Servicios (frente servicios, docs/CONTRATOS.md "Clínica dental"): una línea de un producto `servicio` no registra
# `venta` (no lleva stock). Por cada fila de su receta registra `consumo` del insumo desde la misma bodega:
#   -round(cantidad vendida × receta.cantidad_milesimas / 1000)   (medio hacia arriba, enteros; si da 0 no se registra)
# con la referencia de la factura y la nota "Receta de <servicio>". El costo de la línea (factura_items.costo_unit_centavos)
# es el de su receta (Producto#costo_receta_centavos: Σ costo promedio del insumo × cantidad / 1000), así el margen de
# los reportes descuenta lo que se gastó. Un insumo desactivado después de armar la receta se gasta igual. Los insumos
# pueden quedar en negativo: van en stock_negativo como cualquier producto.
#
#   resultado = Ventas::Cobrar.new(sesion_caja:, usuario:).cobrar!(
#     lineas: [ { producto:, cantidad_milesimas: 1500, descuento_centavos: 0 } ],
#     cliente_documento: "08019005123499",   # RTN (14), identidad (13) o nil (CONSUMIDOR FINAL)
#     cliente_nombre: "Distribuidora, S.A.", # obligatorio con un RTN nuevo y sobre L 10,000 sin RTN
#     forma: :efectivo, efectivo_recibido_centavos: 50_000, referencia: nil,
#     token_cobro: "3f6c…",                  # uno por carga de la pantalla de venta (idempotencia del cobro)
#     serie_vista: 41                        # último número de la serie que vio la pantalla (páginas sin token)
#   )
#   resultado.factura / .pago / .stock_negativo (existencias que quedaron < 0) / .repetida?
#
# Límite de descuento (docs/DECISIONES.md, 22 de diciembre de 2026): con empresas.descuento_libre_pct puesto, cada
# línea puede descontar sin autorización hasta ese % de su ganancia (Ventas::LimiteDescuento) y nunca dejar menos de
# L 1.00 por unidad. Si alguna pasa del límite, autoriza quien cobra si es admin o supervisor de la tienda; si no,
# hay que pasar `autorizador:` (Usuario admin o supervisor activo de la empresa con esa tienda) y su `pin:`. Si no,
# Ventas::DescuentoRequiereAutorizacion (con las líneas). El PIN se revisa antes de la transacción del cobro (un
# intento fallido queda contado aunque el cobro se rechace) y la autorización queda en AutorizacionDescuento.
#
# El precio sale siempre del producto (nunca de la pantalla). Lanza Ventas::Error o Facturacion::Error con un
# mensaje para el cajero; en ese caso no queda factura, ni pago, ni kardex, ni número consumido.
# Una caja cuya bodega está inactiva no cobra (Ventas::Error antes de emitir: el kardex no la aceptaría).
#
# Doble clic / reenvío con token: la pantalla manda `token_cobro` (SecureRandom, uno por carga) y el pago de la
# venta lo guarda (`pagos.token_cobro`, índice único por empresa). Dentro de la transacción, si ya hay un pago
# con ese token en esta sesión de caja y es la misma venta, se devuelve su factura (repetida? = true) sin emitir
# otra; si el token es de otra venta (una pantalla vieja reenviada con otro carrito), se rechaza para que el cajero
# la revise. Con token no se mira `serie_vista`: dos pestañas de la misma caja cobran ventas distintas aunque el
# carrito sea igual. Si dos envíos con el mismo token llegaran a insertar a la vez, el índice único rechaza el
# segundo y se devuelve la factura del primero.
#
# Doble clic / reenvío sin token (una pantalla cargada antes de que existiera): `serie_vista`. Dentro de la
# transacción (SQLite la abre con
# BEGIN IMMEDIATE: los cobros de la base se hacen uno tras otro) se compara con la serie de la caja. Si avanzó
# y una de las facturas nuevas de esta sesión y este usuario es la misma venta (mismas líneas, mismo adquirente,
# misma forma de pago y mismo efectivo recibido o referencia), se devuelve esa (repetida? = true) sin emitir otra;
# si no (p. ej. el mismo carrito a otro cliente desde otra pestaña), la venta se rechaza para que el cajero la
# revise y la cobre de nuevo con la serie actual.
class Ventas::Cobrar
  Resultado = Data.define(:factura, :pago, :stock_negativo, :repetida) do
    def repetida? = repetida
  end

  UNIDADES_ENTERAS = %w[UND].freeze
  # Tope de una línea: 1,000,000 unidades (en milésimas). Más es un error de dedo y no cabe en las columnas.
  CANTIDAD_MAXIMA = 1_000_000 * Cantidad::ESCALA

  attr_reader :sesion_caja, :usuario

  # Valor de la línea antes del descuento, como lo redondea invoicehn (medio centavo hacia arriba).
  # Solo para validar el descuento y mostrar el carrito; los montos de la factura los calcula invoicehn.
  def self.valor_linea(precio_centavos, cantidad_milesimas)
    (precio_centavos * cantidad_milesimas + Cantidad::ESCALA / 2) / Cantidad::ESCALA
  end

  def initialize(sesion_caja:, usuario:)
    @sesion_caja = sesion_caja
    @usuario = usuario
  end

  def cobrar!(lineas:, forma:, cliente_documento: nil, cliente_nombre: nil, efectivo_recibido_centavos: nil,
              referencia: nil, token_cobro: nil, serie_vista: nil, cotizacion: nil, autorizador: nil, pin: nil)
    token_cobro = Pago.normalizar_token_cobro(token_cobro)
    ActsAsTenant.with_tenant(sesion_caja.empresa) do
      verificar_cotizacion_empresa!(cotizacion) if cotizacion
      lineas = verificar_lineas!(lineas)
      verificar_bodega!
      autorizacion = autorizar_descuentos!(lineas, autorizador:, pin:)
      forma = forma.to_s
      pedido = { lineas: lineas, forma: forma, documento: Cliente.documento_de_venta(cliente_documento),
                 nombre: cliente_nombre, efectivo_recibido_centavos: efectivo_recibido_centavos, referencia: referencia }

      begin
        cobrar_en_transaccion!(pedido, cliente_documento:, cliente_nombre:, efectivo_recibido_centavos:, referencia:,
                               token_cobro:, serie_vista:, cotizacion:, autorizacion:)
      rescue ActiveRecord::RecordNotUnique
        # Otro envío con el mismo token guardó su pago primero: es el mismo cobro.
        raise unless token_cobro && (repetida = venta_con_token(token_cobro, pedido))

        resultado_repetido(repetida)
      end
    end
  end

  private
    def cobrar_en_transaccion!(pedido, cliente_documento:, cliente_nombre:, efectivo_recibido_centavos:, referencia:,
                               token_cobro:, serie_vista:, cotizacion: nil, autorizacion: nil)
      lineas = pedido[:lineas]
      forma = pedido[:forma]
      Factura.transaction do
        verificar_token_sin_recibo!(token_cobro)
        repetida = token_cobro ? venta_con_token(token_cobro, pedido) : venta_repetida(serie_vista, pedido)
        next resultado_repetido(repetida) if repetida

        cotizacion_abierta = bloquear_cotizacion!(cotizacion) if cotizacion
        cliente, identidad = adquirente(cliente_documento, cliente_nombre)
        factura = Facturacion::Emision.new(sesion_caja: sesion_caja, usuario: usuario).emitir!(
          tipo: :factura, lineas: lineas.map { |linea| con_costo_de_receta(linea) }, cliente: cliente, cliente_identidad: identidad
        )
        raise Ventas::Error, "El total de la venta es #{Dinero.lempiras(0)}: no hay nada que cobrar." unless factura.total_centavos.positive?

        pago = Pago.cobrar!(factura: factura, forma: forma, efectivo_recibido_centavos: efectivo_recibido_centavos,
                            referencia: referencia, token_cobro: token_cobro)
        negativas = lineas.flat_map { |linea| descontar_stock!(factura.numero, linea) }
        cotizacion_abierta&.facturar!(factura)
        if autorizacion
          AutorizacionDescuento.create!(factura: factura, usuario: usuario, **autorizacion)
        end
        Resultado.new(factura: factura, pago: pago, stock_negativo: negativas.reverse.uniq(&:id).reverse, repetida: false)
      end
    end

    # Un token de la pantalla que ya emitió un recibo (Ventas::EmitirRecibo): esa venta ya se cobró con recibo.
    def verificar_token_sin_recibo!(token)
      return if token.nil? || (recibo = Recibo.find_by(token_cobro: token)).nil?

      raise Ventas::Error, "Esta pantalla ya cobró la venta con el recibo #{recibo.referencia}. Revise el carrito y cobre de nuevo."
    end

    def resultado_repetido(factura)
      Resultado.new(factura: factura, pago: factura.pagos.first, stock_negativo: [], repetida: true)
    end

    def caja = sesion_caja.caja

    def verificar_cotizacion_empresa!(cotizacion)
      return if cotizacion.is_a?(Cotizacion) && cotizacion.empresa_id == sesion_caja.empresa_id

      raise Ventas::Error, "La cotización indicada no pertenece a esta empresa."
    end

    # Se verifica antes de emitir la factura: si ya se facturó o canceló, no se consume número de CAI.
    def bloquear_cotizacion!(cotizacion)
      actual = Cotizacion.find_by(id: cotizacion.id)
      raise Ventas::Error, "La cotización indicada no existe." if actual.nil?
      if actual.estado_facturada?
        raise Ventas::Error, "La cotización #{actual.referencia} ya fue facturada (#{actual.factura&.numero})."
      end
      if actual.estado_cancelada?
        raise Ventas::Error, "La cotización #{actual.referencia} está cancelada y no se puede facturar."
      end

      actual
    end

    # La venta descuenta de la bodega de la caja; el kardex no acepta una bodega inactiva.
    def verificar_bodega!
      bodega = caja.bodega
      return if bodega.activa?

      raise Ventas::Error, "La bodega #{bodega.nombre} de #{caja.nombre} está inactiva: no se puede vender desde esta caja. " \
                           "Pida al administrador que le asigne una bodega activa."
    end

    # El pago con este token (de esta empresa: tenant fijado). nil si el token es nuevo.
    def venta_con_token(token, pedido)
      pago = Pago.includes(factura: %i[items pagos]).find_by(token_cobro: token)
      return if pago.nil?

      factura = pago.factura
      return factura if factura.sesion_caja_id == sesion_caja.id && factura.usuario_id == usuario.id &&
                        factura.emitida? && misma_venta?(factura, pedido)

      raise Ventas::Error, "Esta pantalla ya cobró la venta #{factura.numero}. Revise el carrito y cobre de nuevo."
    end

    def verificar_lineas!(lineas)
      lineas = Array(lineas)
      raise Ventas::Error, "Agregue al menos un producto a la venta." if lineas.empty?

      lineas.map do |linea|
        producto = linea.fetch(:producto)
        cantidad = linea.fetch(:cantidad_milesimas)
        descuento = linea.fetch(:descuento_centavos, 0) || 0
        raise ArgumentError, "cantidad_milesimas y descuento_centavos son Integer" unless cantidad.is_a?(Integer) && descuento.is_a?(Integer)

        unless producto.activo?
          raise Ventas::Error, "#{producto.nombre} está desactivado y no se puede vender."
        end
        raise Ventas::Error, "La cantidad de #{producto.nombre} debe ser mayor que cero." unless cantidad.positive?
        if cantidad > CANTIDAD_MAXIMA
          raise Ventas::Error, "La cantidad de #{producto.nombre} pasa del máximo de #{Cantidad.formatear(CANTIDAD_MAXIMA)}."
        end
        if UNIDADES_ENTERAS.include?(producto.unidad) && (cantidad % Cantidad::ESCALA).nonzero?
          raise Ventas::Error, "#{producto.nombre} se vende por unidad: la cantidad debe ser entera."
        end

        verificar_receta!(producto, cantidad) if producto.servicio?

        valor = Ventas::Cobrar.valor_linea(producto.precio_centavos, cantidad)
        if descuento.negative? || descuento > valor
          raise Ventas::Error,
                "El descuento de #{producto.nombre} debe estar entre #{Dinero.lempiras(0)} y #{Dinero.lempiras(valor)}."
        end

        { producto: producto, cantidad_milesimas: cantidad, precio_unit_centavos: producto.precio_centavos,
          descuento_centavos: descuento }
      end
    end

    # Límite de descuento (Ventas::LimiteDescuento). nil si nada pasa del límite libre (o la regla está apagada);
    # si alguna línea pasa, { autorizado_por:, porcentaje: } para AutorizacionDescuento. Ver el encabezado.
    def autorizar_descuentos!(lineas, autorizador:, pin:)
      limite = Ventas::LimiteDescuento.de(sesion_caja.empresa)
      return unless limite.activo?

      revisadas = lineas.map do |linea|
        limite.linea(producto: linea[:producto], cantidad_milesimas: linea[:cantidad_milesimas],
                     descuento_centavos: linea[:descuento_centavos], costo_unit_centavos: costo_unitario(linea[:producto]))
      end
      if (bajo = revisadas.find(&:bajo_piso?))
        raise Ventas::Error, "El descuento de #{bajo.producto.nombre} deja menos de " \
                             "#{Dinero.lempiras(Ventas::LimiteDescuento::PISO_POR_UNIDAD_CENTAVOS)} por unidad: " \
                             "lo más que se puede descontar es #{Dinero.lempiras(bajo.maximo)}."
      end
      excedidas = revisadas.select(&:requiere_autorizacion?)
      return if excedidas.empty?

      { autorizado_por: quien_autoriza!(excedidas, autorizador, pin), porcentaje: limite.porcentaje }
    end

    def quien_autoriza!(excedidas, autorizador, pin)
      return usuario if puede_autorizar?(usuario)
      raise Ventas::DescuentoRequiereAutorizacion.new(excedidas) if autorizador.nil?
      unless autorizador.id != usuario.id && puede_autorizar?(autorizador)
        raise Ventas::DescuentoRequiereAutorizacion.new(excedidas, "#{autorizador.nombre} no puede autorizar descuentos en esta tienda.")
      end

      case autorizador.verificar_pin(pin)
      when :ok then autorizador
      when :sin_pin
        raise Ventas::DescuentoRequiereAutorizacion.new(excedidas, "#{autorizador.nombre} todavía no tiene PIN de autorización (lo pone en Mi PIN).")
      when :bloqueado
        raise Ventas::DescuentoRequiereAutorizacion.new(
          excedidas, "El PIN de #{autorizador.nombre} está bloqueado por intentos fallidos: espere " \
                     "#{Usuario::PinAutorizacion::PIN_BLOQUEO.in_minutes.to_i} minutos o pida a otra persona."
        )
      else raise Ventas::DescuentoRequiereAutorizacion.new(excedidas, "PIN incorrecto.")
      end
    end

    # Admin o supervisor activo de esta empresa, con todas las tiendas o con la de la caja.
    def puede_autorizar?(persona)
      return false unless persona&.activo?

      membresia = Membresia.activas.find_by(usuario_id: persona.id, empresa_id: sesion_caja.empresa_id)
      membresia.present? && (membresia.tienda_id.nil? || membresia.tienda_id == caja.tienda_id) &&
        Permisos.permite?(membresia.rol, :autorizar_descuentos)
    end

    # El costo que guardará la línea (fiscal): la receta en un servicio, el costo promedio en un bien.
    def costo_unitario(producto) = producto.servicio? ? producto.costo_receta_centavos(receta(producto)) : producto.costo_centavos

    def adquirente(documento, nombre)
      nombre = nombre.to_s.strip.presence
      tipo, numero = Cliente.documento_de_venta(documento)

      case tipo
      when :rtn then [ Cliente.con_rtn!(numero, nombre: nombre), nil ]
      when :identidad then [ nil, { nombre: nombre, numero: numero } ]
      else [ nil, (nombre && { nombre: nombre, numero: nil }) ]
      end
    end

    # Existencias que quedaron en negativo ([] si ninguna). `referencia`: el número de la factura (o del recibo).
    def descontar_stock!(referencia, linea)
      return consumir_receta!(referencia, linea) if linea[:producto].servicio?

      resultado = Inventario::Kardex.registrar!(
        bodega: caja.bodega, producto: linea[:producto], tipo: :venta,
        cantidad_milesimas: -linea[:cantidad_milesimas], referencia: referencia, usuario: usuario
      )
      resultado.stock_negativo? ? [ resultado.existencia ] : []
    end

    # La receta del servicio, cargada una vez por cobro (con sus insumos).
    def receta(servicio)
      (@recetas ||= {})[servicio.id] ||= servicio.receta_items.includes(:insumo).order(:id).to_a
    end

    # Lo que gasta del insumo `cantidad` del servicio: medio hacia arriba, en enteros.
    def consumo_milesimas(cantidad, item) = (cantidad * item.cantidad_milesimas + Cantidad::ESCALA / 2) / Cantidad::ESCALA

    # Antes de emitir: que el consumo quepa en el kardex (una receta enorme por una cantidad enorme).
    def verificar_receta!(servicio, cantidad)
      receta(servicio).each do |item|
        next unless Inventario::Limites.cantidad_excedida?(consumo_milesimas(cantidad, item))

        raise Ventas::Error, "#{servicio.nombre} gasta demasiado de #{item.insumo.nombre} " \
                             "(máximo #{Cantidad.formatear(Inventario::Limites::CANTIDAD_MAXIMA_MILESIMAS)}): revise la cantidad."
      end
    end

    # La línea para fiscal: un servicio lleva el costo de su receta (0 sin receta); un bien, el costo promedio (fiscal).
    def con_costo_de_receta(linea)
      servicio = linea[:producto]
      servicio.servicio? ? linea.merge(costo_unit_centavos: servicio.costo_receta_centavos(receta(servicio))) : linea
    end

    def consumir_receta!(referencia, linea)
      servicio = linea[:producto]
      receta(servicio).filter_map do |item|
        cantidad = consumo_milesimas(linea[:cantidad_milesimas], item)
        next if cantidad.zero?

        resultado = Inventario::Kardex.registrar!(
          bodega: caja.bodega, producto: item.insumo, tipo: :consumo, cantidad_milesimas: -cantidad,
          referencia: referencia, usuario: usuario, nota: "Receta de #{servicio.nombre}"
        )
        resultado.existencia if resultado.stock_negativo?
      end
    rescue Inventario::Kardex::SinStock => error # respaldo: Producto::Servicio no deja que un insumo pase a servicio
      raise Ventas::Error, "La receta de #{servicio.nombre} usa #{error.producto.nombre}, que es un servicio: corrija la receta."
    end

    def venta_repetida(serie_vista, pedido)
      return if serie_vista.nil?

      ultimo = SerieDocumento.ultimo_numero(caja, :factura)
      return if ultimo == serie_vista

      desde = format("%s-%08d", caja.identificador(:factura), serie_vista.to_i)
      nuevas = Factura.factura.emitida.where(sesion_caja: sesion_caja, usuario: usuario).where("numero > ?", desde)
                      .includes(:items, :pagos).order(:numero)
      repetida = nuevas.detect { |factura| misma_venta?(factura, pedido) }
      repetida or raise Ventas::Error,
                        "Se registró otra venta en #{caja.nombre} desde que se cargó esta pantalla. " \
                        "Revise la venta y cobre de nuevo."
    end

    # La factura ya emitida es este mismo cobro (un doble clic o un reenvío), no otra venta con el mismo carrito.
    def misma_venta?(factura, pedido)
      pago = factura.pagos.first
      return false unless pago && pago.forma == pedido[:forma]
      return false unless lineas_de_factura(factura) == lineas_del_pedido(pedido[:lineas])
      return false unless mismo_adquirente?(factura, pedido[:documento], pedido[:nombre])

      if pago.forma_efectivo?
        pago.efectivo_recibido_centavos == (pedido[:efectivo_recibido_centavos] || factura.total_centavos)
      else
        pago.referencia.to_s == pedido[:referencia].to_s.strip
      end
    end

    def lineas_del_pedido(lineas)
      lineas.map { |l| [ l[:producto].id, l[:cantidad_milesimas], l[:precio_unit_centavos], l[:descuento_centavos] ] }.sort
    end

    def lineas_de_factura(factura)
      factura.items.map { |i| [ i.producto_id, i.cantidad_milesimas, i.precio_unit_centavos, i.descuento_centavos ] }.sort
    end

    # Con RTN basta el RTN (el nombre lo pone el cliente registrado); sin RTN, la identidad y el nombre impreso.
    def mismo_adquirente?(factura, documento, nombre)
      tipo, numero = documento
      return factura.cliente_rtn == numero if tipo == :rtn
      return false if factura.cliente_rtn.present? || factura.cliente_identidad.to_s != numero.to_s

      nombre_impreso = nombre.to_s.strip.presence || Invoicehn::Customer::CONSUMIDOR_FINAL_LEGEND
      factura.cliente_nombre.to_s.squish.downcase == nombre_impreso.squish.downcase
    end
end
