# Cobro de una venta en caja (docs/CONTRATOS.md, "Costuras entre frentes": pos → kardex y pagos).
# Todo o nada, en una sola transacción:
#   1. Facturacion::Emision#emitir! (fiscal): la Factura (01) con su número, CAI, items y `documento`.
#   2. El pago por el total de la factura (efectivo con recibido y vuelto).
#   3. Inventario::Kardex.registrar!(tipo: :venta) por línea, desde la bodega de la caja (stock negativo se
#      permite: el resultado lo avisa).
#
#   resultado = Ventas::Cobrar.new(sesion_caja:, usuario:).cobrar!(
#     lineas: [ { producto:, cantidad_milesimas: 1500, descuento_centavos: 0 } ],
#     cliente_documento: "08019005123499",   # RTN (14), identidad (13) o nil (CONSUMIDOR FINAL)
#     cliente_nombre: "Distribuidora, S.A.", # obligatorio con un RTN nuevo y sobre L 10,000 sin RTN
#     forma: :efectivo, efectivo_recibido_centavos: 50_000, referencia: nil,
#     serie_vista: 41                        # último número de la serie que vio la pantalla (doble clic)
#   )
#   resultado.factura / .pago / .stock_negativo (existencias que quedaron < 0) / .repetida?
#
# El precio sale siempre del producto (nunca de la pantalla). Lanza Ventas::Error o Facturacion::Error con un
# mensaje para el cajero; en ese caso no queda factura, ni pago, ni kardex, ni número consumido.
#
# Doble clic / reenvío: la pantalla manda `serie_vista`. Dentro de la transacción (SQLite la abre con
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
              referencia: nil, serie_vista: nil)
    ActsAsTenant.with_tenant(sesion_caja.empresa) do
      lineas = verificar_lineas!(lineas)
      forma = forma.to_s

      Factura.transaction do
        pedido = { lineas: lineas, forma: forma, documento: Cliente.documento_de_venta(cliente_documento),
                   nombre: cliente_nombre, efectivo_recibido_centavos: efectivo_recibido_centavos, referencia: referencia }
        if (repetida = venta_repetida(serie_vista, pedido))
          next Resultado.new(factura: repetida, pago: repetida.pagos.first, stock_negativo: [], repetida: true)
        end

        cliente, identidad = adquirente(cliente_documento, cliente_nombre)
        factura = Facturacion::Emision.new(sesion_caja: sesion_caja, usuario: usuario).emitir!(
          tipo: :factura, lineas: lineas, cliente: cliente, cliente_identidad: identidad
        )
        raise Ventas::Error, "El total de la venta es #{Dinero.lempiras(0)}: no hay nada que cobrar." unless factura.total_centavos.positive?

        pago = Pago.cobrar!(factura: factura, forma: forma, efectivo_recibido_centavos: efectivo_recibido_centavos,
                            referencia: referencia)
        negativas = lineas.filter_map { |linea| descontar_stock!(factura, linea) }
        Resultado.new(factura: factura, pago: pago, stock_negativo: negativas.uniq(&:id), repetida: false)
      end
    end
  end

  private
    def caja = sesion_caja.caja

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

        valor = Ventas::Cobrar.valor_linea(producto.precio_centavos, cantidad)
        if descuento.negative? || descuento > valor
          raise Ventas::Error,
                "El descuento de #{producto.nombre} debe estar entre #{Dinero.lempiras(0)} y #{Dinero.lempiras(valor)}."
        end

        { producto: producto, cantidad_milesimas: cantidad, precio_unit_centavos: producto.precio_centavos,
          descuento_centavos: descuento }
      end
    end

    def adquirente(documento, nombre)
      nombre = nombre.to_s.strip.presence
      tipo, numero = Cliente.documento_de_venta(documento)

      case tipo
      when :rtn then [ Cliente.con_rtn!(numero, nombre: nombre), nil ]
      when :identidad then [ nil, { nombre: nombre, numero: numero } ]
      else [ nil, (nombre && { nombre: nombre, numero: nil }) ]
      end
    end

    def descontar_stock!(factura, linea)
      resultado = Inventario::Kardex.registrar!(
        bodega: caja.bodega, producto: linea[:producto], tipo: :venta,
        cantidad_milesimas: -linea[:cantidad_milesimas], referencia: factura.numero, usuario: usuario
      )
      resultado.existencia if resultado.stock_negativo?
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
