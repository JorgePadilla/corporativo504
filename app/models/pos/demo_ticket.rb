# Ticket demo de entrenamiento (frente pos): recalcula el desglose ISV como una venta real, pero no escribe nada
# en la base (sin CAI, sin Factura, sin kardex, sin pagos, sin cierres). Solo para práctica con el módulo demo
# activo (lo enciende la consola plataforma por tienda; Pos::VentaPolicy#demo? autoriza la impresión).
#
# El número lo escribe el usuario (máx. 20 caracteres) y el ticket lo muestra como el correlativo completo de la
# caja (p. ej. 000-001-01-00000120), igual que la factura real. Las verificaciones de líneas y el manejo de montos
# duplican a Cotizacion::Registro#verificar_lineas! y #centavos_de_money a propósito: son del mismo frente pos y
# el demo no las toca para no regresionar las cotizaciones que ya están en producción.
class Pos::DemoTicket
  FORMATO_NUMERO = /\A[0-9A-Za-z\- ]{1,20}\z/

  Linea = Data.define(:producto, :cantidad_milesimas, :precio_unit_centavos, :descuento_centavos,
                      :descripcion, :tipo_isv, :total_centavos)
  Resultado = Data.define(:numero, :correlativo, :lineas, :total_centavos, :descuento_centavos,
                          :subtotal_centavos, :subtotal_exento_centavos, :subtotal_exonerado_centavos,
                          :subtotal_g15_centavos, :subtotal_g18_centavos, :isv15_centavos, :isv18_centavos,
                          :total_en_letras, :resumen)

  def initialize(caja:, numero:, lineas:)
    @caja = caja
    @numero = numero.to_s.strip
    @lineas = Array(lineas)
  end

  def calcular!
    verificar_caja!
    verificar_numero!
    lineas = verificar_lineas!
    resumen, items_ihn = calcular_montos(lineas)
    armar_resultado(lineas, items_ihn, resumen)
  end

  private
    def verificar_caja!
      raise ArgumentError, "caja debe ser una Caja" unless @caja.is_a?(Caja)

      tienda = @caja.tienda
      raise Ventas::Error, "La tienda #{tienda.nombre} no tiene el modo demo activo." unless tienda.demo_activo?
      raise Ventas::Error, "La tienda #{tienda.nombre} está inactiva." unless tienda.activa?
    end

    def verificar_numero!
      return if FORMATO_NUMERO.match?(@numero)

      raise Ventas::Error, "Escriba el número del ticket demo (máximo 20 caracteres)."
    end

    # El correlativo completo de la caja, como lo imprime la factura real: el número manual del usuario es la
    # parte final (con ceros a la izquierda si es solo dígitos; tal cual si trae letras o guiones).
    def correlativo
      prefijo = @caja.identificador(:factura)
      return format("%s-%08d", prefijo, @numero.to_i) if @numero.match?(/\A\d+\z/)

      "#{prefijo}-#{@numero}"
    end

    # Igual que Cotizacion::Registro#verificar_lineas! (duplicado a propósito, ver comentario de la clase).
    def verificar_lineas!
      raise Ventas::Error, "Agregue al menos un producto al ticket demo." if @lineas.empty?

      @lineas.map do |linea|
        producto = linea.fetch(:producto)
        # El controlador ya garantiza el tenant, pero por defensa en profundidad el ticket rechaza un producto
        # que no sea de la empresa de la caja (como Ventas::Cobrar con la cotización).
        unless producto.empresa_id == @caja.empresa_id
          raise Ventas::Error, "#{producto.nombre} no pertenece a la empresa de esta caja."
        end
        cantidad = linea.fetch(:cantidad_milesimas)
        descuento = linea.fetch(:descuento_centavos, 0) || 0
        unless cantidad.is_a?(Integer) && descuento.is_a?(Integer)
          raise ArgumentError, "cantidad_milesimas y descuento_centavos son Integer"
        end

        unless producto.activo?
          raise Ventas::Error, "#{producto.nombre} está desactivado y no se puede imprimir en el demo."
        end
        raise Ventas::Error, "La cantidad de #{producto.nombre} debe ser mayor que cero." unless cantidad.positive?
        if cantidad > Ventas::Cobrar::CANTIDAD_MAXIMA
          raise Ventas::Error,
                "La cantidad de #{producto.nombre} pasa del máximo de #{Cantidad.formatear(Ventas::Cobrar::CANTIDAD_MAXIMA)}."
        end
        if Ventas::Cobrar::UNIDADES_ENTERAS.include?(producto.unidad) && (cantidad % Cantidad::ESCALA).nonzero?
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

    def calcular_montos(lineas)
      items_ihn = lineas.map do |linea|
        producto = linea[:producto]
        Invoicehn::LineItem.new(
          description: producto.nombre,
          quantity: Cantidad.a_rational(linea[:cantidad_milesimas]),
          unit_price: Invoicehn::Money.new(Rational(linea[:precio_unit_centavos], 100)),
          discount: Invoicehn::Money.new(Rational(linea[:descuento_centavos], 100)),
          treatment: producto.tratamiento_isv
        )
      end
      resumen = Invoicehn::TaxSummary.new(items_ihn, prices_include_isv: true)
      total = centavos_de_money(resumen.total)
      unless total.positive?
        raise Ventas::Error, "El total del ticket demo es #{Dinero.lempiras(0)}: no hay nada que imprimir."
      end

      [ resumen, items_ihn ]
    end

    def armar_resultado(lineas, items_ihn, resumen)
      base = ->(tratamiento) { centavos_de_money(resumen.bucket_for(tratamiento).base) }
      isv = ->(tratamiento) { centavos_de_money(resumen.bucket_for(tratamiento).isv) }
      lineas_resultado = lineas.zip(items_ihn).map do |linea, item_ihn|
        producto = linea[:producto]
        Linea.new(
          producto: producto,
          cantidad_milesimas: linea[:cantidad_milesimas],
          precio_unit_centavos: linea[:precio_unit_centavos],
          descuento_centavos: linea[:descuento_centavos],
          descripcion: producto.nombre,
          tipo_isv: producto.tipo_isv,
          total_centavos: centavos_de_money(item_ihn.included_value.round_statutory)
        )
      end
      Resultado.new(
        numero: @numero,
        correlativo: correlativo,
        lineas: lineas_resultado,
        total_centavos: centavos_de_money(resumen.total),
        descuento_centavos: centavos_de_money(resumen.discount),
        # La fila Subtotal de la factura usa resumen.gross (sin ISV, como la base).
        subtotal_centavos: centavos_de_money(resumen.gross),
        subtotal_exento_centavos: base.(:exento),
        subtotal_exonerado_centavos: base.(:exonerado),
        subtotal_g15_centavos: base.(:gravado_15),
        subtotal_g18_centavos: base.(:gravado_18),
        isv15_centavos: isv.(:gravado_15),
        isv18_centavos: isv.(:gravado_18),
        total_en_letras: Invoicehn::SpanishNumerals.money_to_words(resumen.total),
        # El TaxSummary tal cual lo calculó invoicehn (sin escrituras): el pie lo usa para la leyenda de
        # crédito fiscal mixto (Art. 11 num. 3), igual que la factura real.
        resumen: resumen
      )
    end

    # Igual que Cotizacion::Registro.centavos_de_money (duplicado a propósito, ver comentario de la clase).
    def centavos_de_money(money)
      valor = money.amount * 100
      raise Ventas::Error, "Monto con fracción de centavo: #{money}" unless valor.frac.zero?

      valor.to_i
    end
end
