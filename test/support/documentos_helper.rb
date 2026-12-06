# frozen_string_literal: true

# Crea facturas (01) y notas de crédito (06) completas en la base, sin pasar por el
# código del frente fiscal. Es para las pruebas de caja, reportes y los demás frentes
# que necesitan documentos ya emitidos. Los montos los calcula invoicehn con precios
# con ISV incluido, igual que en producción, y `documento` es el `to_h` real.
#
#   factura = crear_documento!(
#     sesion: sesiones_caja(:abierta),
#     lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2000 },
#               { producto: productos(:aceite), cantidad_milesimas: 1000, descuento_centavos: 400 } ],
#     pagos:  [ { forma: :efectivo, monto_centavos: :total, efectivo_recibido_centavos: 50_000 } ]
#   )
#
# - `lineas`: `precio_unit_centavos` por omisión es el del producto.
# - `pagos`: `monto_centavos: :total` usa el total del documento; el vuelto se calcula solo.
# - `tipo: :nota_credito` con `referencia:` (una factura) crea la NC con su CAI 06.
# - `creada_at:` fija la fecha (UTC) para pruebas de periodos.
# - No toca el kardex ni la serie: eso es del frente que emite de verdad.
module DocumentosHelper
  def crear_documento!(sesion:, lineas:, pagos: [], tipo: :factura, referencia: nil, cliente: nil,
                       creada_at: nil, estado: :emitida, numero: nil)
    empresa = sesion.empresa
    ActsAsTenant.with_tenant(empresa) do
      caja = sesion.caja
      tienda = caja.tienda
      rango = caja.cai_rangos.find_by!(tipo_documento: CaiRango.tipo_documentos.fetch(tipo.to_s))
      identificador = caja.identificador(tipo)
      numero ||= format("%s-%08d", identificador, siguiente_numero_de_prueba(caja, tipo))

      items = lineas.map do |l|
        producto = l[:producto]
        precio = l.fetch(:precio_unit_centavos) { producto.precio_centavos }
        Invoicehn::LineItem.new(
          description: l.fetch(:descripcion) { producto.nombre },
          quantity: Rational(l.fetch(:cantidad_milesimas), 1000),
          unit_price: Invoicehn::Money.new(BigDecimal(precio) / 100),
          discount: Invoicehn::Money.new(BigDecimal(l.fetch(:descuento_centavos, 0)) / 100),
          treatment: producto.tratamiento_isv
        )
      end

      customer = if cliente&.rtn.present?
        Invoicehn::Customer::Taxpayer.new(name: cliente.nombre, rtn: cliente.rtn)
      else
        Invoicehn::Customer::ConsumidorFinal.new
      end

      autorizacion = Invoicehn::Authorization.new(
        cai: rango.cai,
        range_start: format("%s-%08d", identificador, rango.rango_inicial),
        range_end: format("%s-%08d", identificador, rango.rango_final),
        limit_date: rango.fecha_limite
      )

      ref = referencia && Invoicehn::DocumentReference.new(
        correlative: referencia.numero, cai: referencia.cai_rango.cai,
        issue_date: referencia.created_at.in_time_zone.to_date
      )

      doc = Invoicehn::Invoice.new(
        correlative: numero, issuer: empresa.emisor(tienda: tienda), customer: customer,
        authorization: autorizacion, line_items: items, prices_include_isv: true,
        issue_date: (creada_at || Time.current).in_time_zone.to_date,
        reference: ref, motivo: (ref ? "Devolución (prueba)" : nil)
      )
      resumen = doc.summary
      centavos = ->(money) { (money.amount * 100).to_i }
      cubeta = ->(t) { resumen.bucket_for(t) }

      factura = Factura.create!(
        tienda: tienda, sesion_caja: sesion, cai_rango: rango, usuario: sesion.usuario,
        tipo_documento: tipo, numero: numero, estado: :emitida,
        cliente: cliente, cliente_nombre: cliente&.nombre || "CONSUMIDOR FINAL", cliente_rtn: cliente&.rtn,
        subtotal_exento_centavos: centavos.(cubeta.(:exento).base),
        subtotal_exonerado_centavos: centavos.(cubeta.(:exonerado).base),
        subtotal_g15_centavos: centavos.(cubeta.(:gravado_15).base),
        subtotal_g18_centavos: centavos.(cubeta.(:gravado_18).base),
        isv15_centavos: centavos.(cubeta.(:gravado_15).isv),
        isv18_centavos: centavos.(cubeta.(:gravado_18).isv),
        descuento_centavos: centavos.(resumen.discount),
        total_centavos: centavos.(doc.total),
        factura_referencia: referencia, motivo: doc.motivo.presence,
        documento: doc.to_h,
        created_at: creada_at || Time.current
      )

      lineas.zip(items).each do |l, item|
        factura.items.create!(
          producto: l[:producto], descripcion: item.description,
          cantidad_milesimas: l.fetch(:cantidad_milesimas),
          precio_unit_centavos: l.fetch(:precio_unit_centavos) { l[:producto].precio_centavos },
          descuento_centavos: l.fetch(:descuento_centavos, 0),
          costo_unit_centavos: l[:producto]&.costo_centavos.to_i,
          tipo_isv: l[:producto].tipo_isv,
          total_centavos: centavos.(doc.line_value(item))
        )
      end

      pagos.each do |p|
        monto = p[:monto_centavos] == :total ? factura.total_centavos : p.fetch(:monto_centavos)
        recibido = p[:efectivo_recibido_centavos]
        factura.pagos.create!(
          forma: p.fetch(:forma), monto_centavos: monto, referencia: p[:referencia],
          efectivo_recibido_centavos: recibido, vuelto_centavos: recibido && (recibido - monto)
        )
      end

      if estado.to_s == "anulada"
        factura.update!(estado: :anulada, anulada_at: creada_at || Time.current, motivo_anulacion: "Prueba")
      end
      factura
    end
  end

  private
    def siguiente_numero_de_prueba(caja, tipo)
      prefijo = "#{caja.identificador(tipo)}-"
      ultimo = Factura.where("numero LIKE ?", "#{prefijo}%").maximum(:numero)
      ultimo ? ultimo.split("-").last.to_i + 1 : 1
    end
end
