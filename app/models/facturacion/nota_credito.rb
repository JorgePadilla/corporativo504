# Devolución con Nota de Crédito (06) sobre una factura con RTN (docs/PLAN.md, "CAI y facturas"):
#
#   nc = Facturacion::NotaCredito.new(factura:, sesion_caja:, usuario:)
#   nc.lineas                     # => [Facturacion::NotaCredito::Linea] lo que se puede devolver
#   nc.emitir!(cantidades: { "12-2150" => 1_000 }, motivo: "Producto dañado", forma_pago: "efectivo") # => Factura (06)
#
# - Solo admin y supervisor (permiso `emitir_notas_credito`); el controlador además autoriza con FacturaPolicy.
# - La nota se emite en una caja con sesión abierta (`sesion_caja`): su CAI 06, su serie y su cuadre. Lo devuelto
#   se paga con una fila de `pagos` sobre la nota (efectivo: resta en el cierre) y la mercadería entra con kardex
#   `devolucion` (+) a la bodega de esa caja. Emisión, pago y kardex en una transacción: todo o nada.
# - Las líneas se agrupan por producto y precio (`clave` "producto_id-precio"): `factura_items` no guarda de qué
#   línea viene cada devolución, así que lo devuelto antes se cuenta por grupo. Nunca se devuelve más de lo
#   facturado menos lo que ya devolvieron las notas emitidas. El descuento de la línea se devuelve en proporción
#   acumulada (al devolver lo último, completo).
# - La nota que devuelve lo último de una línea vale su saldo: lo que la factura cobró por ella menos lo que ya
#   acreditaron las notas. Cada nota redondea cantidad × precio por separado y la factura lo redondeó una sola vez
#   (1.5 lb a L 33.33 = L 50.00, tres notas de 0.5 lb a L 16.67): si la última pasa del saldo, su descuento absorbe la
#   diferencia. Si queda por debajo (falta un centavo), no hay descuento negativo: ese centavo queda sin devolver
#   (pendiente en invoicehn, docs/DECISIONES.md).
# - La nota acredita lo que la factura cobró: descripción, tarifa de ISV y costo de cada item original, aunque el
#   producto haya cambiado después en el catálogo.
# - Un reenvío del mismo formulario (doble clic, reintento de red) no emite otra nota: si el mismo usuario emitió en la
#   misma caja, hace menos de VENTANA_REPETIDA, una nota sobre la factura con el mismo motivo y las mismas cantidades,
#   se lanza Repetida con esa nota (el controlador lleva a ella). La revisión va dentro de la transacción (IMMEDIATE en
#   SQLite), así que dos envíos simultáneos tampoco emiten dos notas.
# - A consumidor final sin RTN no se emite (bloqueada con aviso, docs/DECISIONES.md): `bloqueo` da el mensaje.
# - Todo rechazo llega como Facturacion::Error.
class Facturacion::NotaCredito
  FORMAS_PAGO = %w[efectivo tarjeta transferencia credito].freeze
  VENTANA_REPETIDA = 2.minutes

  # El mismo formulario llegó otra vez: la nota ya se emitió (`nota`).
  class Repetida < Facturacion::Error
    attr_reader :nota

    def initialize(nota)
      @nota = nota
      super("La nota de crédito #{nota.numero} ya se emitió con estas mismas cantidades hace un momento: no se emitió " \
            "otra. Si el cliente devuelve más, emita una nota nueva en unos minutos o con otro motivo.")
    end
  end

  BLOQUEO_SIN_RTN = "Esta factura es a consumidor final sin RTN: no se le puede emitir nota de crédito " \
                    "(pendiente de definir con el contador). Si la factura tiene un error, anúlela."

  Linea = Data.define(:clave, :producto, :descripcion, :unidad, :precio_unit_centavos, :tipo_isv,
                      :facturado_milesimas, :devuelto_milesimas, :descuento_centavos, :descuento_devuelto_centavos,
                      :costo_unit_centavos, :total_centavos, :total_devuelto_centavos) do
    def disponible_milesimas = facturado_milesimas - devuelto_milesimas
    def agotada? = disponible_milesimas <= 0

    # Descuento que corresponde a devolver `cantidad`: proporcional y acumulado (lo que toca a todo lo devuelto hasta
    # ahora menos lo ya devuelto), así las devoluciones sucesivas nunca pasan del descuento de la factura y al
    # devolver lo último se completa exacto.
    def descuento_para(cantidad)
      acumulado = Rational(descuento_centavos * (devuelto_milesimas + cantidad), facturado_milesimas).round
      (acumulado - descuento_devuelto_centavos).clamp(0, descuento_centavos - descuento_devuelto_centavos)
    end

    # El descuento de la línea de la nota: el proporcional, salvo al devolver lo último de la línea, donde es el que
    # deja la línea de la nota en el saldo (round(cantidad × precio) − saldo), nunca negativo.
    def descuento_nota(cantidad)
      return descuento_para(cantidad) unless cantidad == disponible_milesimas

      bruto = Rational(cantidad * precio_unit_centavos, 1_000).round
      saldo = total_centavos - total_devuelto_centavos
      (bruto - saldo).clamp(0, bruto)
    end
  end

  attr_reader :factura, :sesion_caja, :usuario

  def initialize(factura:, usuario:, sesion_caja: nil)
    @factura = factura
    @sesion_caja = sesion_caja
    @usuario = usuario
  end

  # El aviso que impide la nota (o nil si se puede emitir).
  def bloqueo
    if !factura.factura?
      "Solo se emite nota de crédito sobre una factura (01)."
    elsif factura.anulada?
      "La factura #{factura.numero} está anulada: no admite nota de crédito."
    elsif factura.cliente_rtn.blank?
      BLOQUEO_SIN_RTN
    elsif lineas.none? { |linea| !linea.agotada? }
      "Todo lo de la factura #{factura.numero} ya se devolvió con notas de crédito."
    end
  end

  def lineas
    @lineas ||= con_tenant { calcular_lineas }
  end

  def emitir!(cantidades:, motivo:, forma_pago: "efectivo")
    con_tenant do
      verificar_permiso!
      raise Facturacion::Error, "Escoja una caja con sesión abierta para emitir la nota de crédito." if sesion_caja.nil?
      unless sesion_caja.empresa_id == factura.empresa_id
        raise ArgumentError, "la sesión de caja no es de #{factura.empresa.nombre_visible}"
      end

      forma = forma_pago.to_s
      raise Facturacion::Error, "Escoja cómo se paga lo devuelto." unless FORMAS_PAGO.include?(forma)

      Factura.transaction do
        @lineas = nil # se recalcula dentro de la transacción: otra nota pudo devolver algo
        if (anterior = repetida(cantidades, motivo))
          raise Repetida, anterior
        end
        if (mensaje = bloqueo)
          raise Facturacion::Error, mensaje
        end

        devueltas = lineas_a_devolver(cantidades)
        nota = Facturacion::Emision.new(sesion_caja: sesion_caja, usuario: usuario).emitir!(
          tipo: :nota_credito, cliente: cliente!, referencia: factura, motivo: motivo,
          lineas: devueltas.map do |linea, cantidad|
            { producto: linea.producto, cantidad_milesimas: cantidad, precio_unit_centavos: linea.precio_unit_centavos,
              descuento_centavos: linea.descuento_nota(cantidad), descripcion: linea.descripcion,
              tipo_isv: linea.tipo_isv, costo_unit_centavos: linea.costo_unit_centavos }
          end
        )
        nota.pagos.create!(forma: forma, monto_centavos: nota.total_centavos) if nota.total_centavos.positive?
        devolver_stock!(nota, devueltas)
        nota
      end
    end
  rescue ActiveRecord::RecordInvalid => error
    raise Facturacion::Error, "No se pudo emitir la nota de crédito: #{error.record.errors.full_messages.to_sentence}"
  rescue Inventario::Kardex::BodegaInactiva => error # la devolución entra a la bodega de la caja
    raise Facturacion::Error, "No se pudo emitir la nota de crédito: #{error.message}"
  end

  private
    def con_tenant(&) = ActsAsTenant.with_tenant(factura.empresa, &)

    def verificar_permiso!
      membresia = usuario && Membresia.find_by(usuario_id: usuario.id, empresa_id: factura.empresa_id, activa: true)
      return if membresia && Permisos.permite?(membresia.rol, :emitir_notas_credito)

      raise Facturacion::Error, "Solo un supervisor o un administrador puede emitir notas de crédito."
    end

    def calcular_lineas
      devuelto = devuelto_por_clave
      factura.items.includes(:producto).where.not(producto_id: nil).order(:id).group_by { |item| clave(item) }
             .map do |clave, items|
        primero = items.first
        ya = devuelto.fetch(clave, { cantidad: 0, descuento: 0, total: 0 })
        Linea.new(clave: clave, producto: primero.producto, descripcion: primero.descripcion,
                  unidad: primero.producto.unidad, precio_unit_centavos: primero.precio_unit_centavos,
                  tipo_isv: primero.tipo_isv, facturado_milesimas: items.sum(&:cantidad_milesimas),
                  devuelto_milesimas: ya[:cantidad], descuento_centavos: items.sum(&:descuento_centavos),
                  descuento_devuelto_centavos: ya[:descuento], costo_unit_centavos: primero.costo_unit_centavos,
                  total_centavos: items.sum(&:total_centavos), total_devuelto_centavos: ya[:total])
      end
    end

    # Lo que ya devolvieron las notas de crédito emitidas sobre la factura, por grupo.
    def devuelto_por_clave
      notas = Factura.nota_credito.emitida.where(factura_referencia_id: factura.id).select(:id)
      FacturaItem.where(factura_id: notas).where.not(producto_id: nil)
                 .each_with_object(Hash.new { |h, k| h[k] = { cantidad: 0, descuento: 0, total: 0 } }) do |item, suma|
        suma[clave(item)][:cantidad] += item.cantidad_milesimas
        suma[clave(item)][:descuento] += item.descuento_centavos
        suma[clave(item)][:total] += item.total_centavos
      end
    end

    def clave(item) = "#{item.producto_id}-#{item.precio_unit_centavos}"

    # Una nota emitida hace un momento por el mismo usuario, en la misma caja, sobre esta factura, con el mismo motivo
    # y exactamente las mismas cantidades (o nil).
    def repetida(cantidades, motivo)
      pedido = cantidades.to_h.transform_keys(&:to_s).reject { |_clave, cantidad| cantidad.nil? || cantidad == 0 }
      return if pedido.empty? || usuario.nil?

      Factura.nota_credito.emitida
             .where(factura_referencia_id: factura.id, usuario_id: usuario.id, sesion_caja_id: sesion_caja.id,
                    motivo: motivo.to_s.strip, created_at: VENTANA_REPETIDA.ago..)
             .includes(:items).order(id: :desc)
             .detect { |nota| cantidades_de(nota) == pedido }
    end

    def cantidades_de(nota)
      nota.items.group_by { |item| clave(item) }.transform_values { |items| items.sum(&:cantidad_milesimas) }
    end

    # [[Linea, cantidad_milesimas]] de lo que se devuelve; valida contra lo disponible.
    def lineas_a_devolver(cantidades)
      cantidades = cantidades.to_h.transform_keys(&:to_s)
      desconocidas = cantidades.keys - lineas.map(&:clave)
      raise ArgumentError, "líneas que no son de la factura: #{desconocidas.join(", ")}" if desconocidas.any?

      devueltas = lineas.filter_map do |linea|
        cantidad = cantidades[linea.clave]
        next if cantidad.nil? || cantidad.zero?
        raise ArgumentError, "cantidad_milesimas debe ser Integer, se recibió #{cantidad.class}" unless cantidad.is_a?(Integer)

        if cantidad.negative? || cantidad > linea.disponible_milesimas
          raise Facturacion::Error,
                "#{linea.descripcion}: se pueden devolver hasta #{Cantidad.formatear(linea.disponible_milesimas, unidad: linea.unidad)}."
        end
        [ linea, cantidad ]
      end
      raise Facturacion::Error, "Indique qué se devuelve: al menos una cantidad mayor que cero." if devueltas.empty?

      devueltas
    end

    # El Cliente del catálogo con el RTN de la factura (la nota necesita nombre y RTN del adquirente).
    def cliente!
      factura.cliente || Cliente.find_by(rtn: factura.cliente_rtn) or
        raise Facturacion::Error, "El cliente con RTN #{factura.cliente_rtn} no está registrado: regístrelo antes de la nota de crédito."
    end

    def devolver_stock!(nota, devueltas)
      bodega = sesion_caja.caja.bodega
      devueltas.each do |linea, cantidad|
        Inventario::Kardex.registrar!(
          bodega: bodega, producto: linea.producto, tipo: :devolucion, cantidad_milesimas: cantidad,
          costo_unit_centavos: linea.costo_unit_centavos, referencia: nota.numero, usuario: usuario,
          nota: "Devolución de la factura #{factura.numero}"
        )
      end
    end
end
