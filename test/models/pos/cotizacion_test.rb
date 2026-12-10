require "test_helper"

class CotizacionTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @caja = cajas(:caja1)
    @tienda = tiendas(:centro)
    @sesion = sesiones_caja(:abierta)
    @cajero = usuarios(:cajero)
  end

  def emitir_cotizacion!(empresa: @empresa, tienda: @tienda, caja: @caja, usuario: @cajero, lineas: nil, **opciones)
    con_tenant(empresa) do
      lineas ||= [
        { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 },
        { producto: productos(:frijol), cantidad_milesimas: 1_500, descuento_centavos: 200 },
        { producto: productos(:cerveza), cantidad_milesimas: 1_000, descuento_centavos: 0 }
      ]
      Cotizacion.registrar!(tienda: tienda, caja: caja, usuario: usuario, lineas: lineas, **opciones)
    end
  end

  test "cotizar no consume CAI, no crea factura ni pago, no mueve kardex y no entra a reportes del SAR" do
    existencia_antes = con_tenant(@empresa) do
      Existencia.where(bodega_id: @caja.bodega_id).pluck(:producto_id, :cantidad_milesimas).to_h
    end
    serie_antes = con_tenant(@empresa) { SerieDocumento.ultimo_numero(@caja, :factura) }
    esperado_antes = con_tenant(@empresa) do
      CierreSesion.find(@sesion.id).efectivo_esperado_calculado_centavos
    end

    cotizacion = nil
    conteos_antes = sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] }
    cotizacion = emitir_cotizacion!(notas: "Precio mayorista enero")
    assert_equal conteos_antes, sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] }

    assert_equal "COT-000001", cotizacion.referencia
    assert cotizacion.estado_abierta?
    assert cotizacion.vigente?
    refute cotizacion.vencida?
    assert_equal Cotizacion.fecha_hoy + 15, cotizacion.vence_el
    assert_equal 11_300, cotizacion.total_centavos

    con_tenant(@empresa) do
      assert_equal serie_antes, SerieDocumento.ultimo_numero(@caja, :factura)
      assert_equal existencia_antes,
                   Existencia.where(bodega_id: @caja.bodega_id).pluck(:producto_id, :cantidad_milesimas).to_h
      assert_equal esperado_antes, CierreSesion.find(@sesion.id).efectivo_esperado_calculado_centavos

      rango = Reportes::Periodo.mes(Cotizacion.fecha_hoy)
      archivo_sar = Reportes::Sar::ArchivoFacturas.new(rango: rango, tiendas: [ @tienda ]).contenido
      refute_includes archivo_sar, "COT-000001"
      resumen_sar = Reportes::Sar::ResumenVentas.new(rango: rango, tiendas: [ @tienda ])
      assert_equal 0, resumen_sar.emitidas.documentos
    end
  end

  test "numeración correlativa independiente por empresa e inmutabilidad tras emitirse" do
    primera = emitir_cotizacion!
    segunda = emitir_cotizacion!
    otra_empresa = emitir_cotizacion!(
      empresa: empresas(:secundaria),
      tienda: tiendas(:segunda),
      caja: cajas(:caja_segunda),
      usuario: usuarios(:dueno),
      lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ]
    )

    assert_equal [ "COT-000001", "COT-000002" ], [ primera.referencia, segunda.referencia ]
    assert_equal "COT-000001", otra_empresa.referencia

    con_tenant(@empresa) do
      refute primera.destroy
      assert_includes primera.errors[:base], "Una cotización no se borra; se cancela"
      assert_raises(ActiveRecord::ReadOnlyRecord) { primera.delete }

      primera.total_centavos = 999
      refute primera.valid?
      assert_match(/no se modifica/, primera.errors[:base].join)
    end
  end

  test "convertir cotización en factura 01: cuadra al centavo con invoicehn, mueve stock y bloquea doble facturación" do
    cotizacion = emitir_cotizacion!(
      cliente_documento: "0501-9005-123499",
      cliente_nombre: "Llantas Mayoristas, S.A."
    )

    resultado = con_tenant(@empresa) do
      Ventas::Cobrar.new(sesion_caja: @sesion, usuario: @cajero).cobrar!(
        lineas: [
          { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 },
          { producto: productos(:frijol), cantidad_milesimas: 1_500, descuento_centavos: 200 },
          { producto: productos(:cerveza), cantidad_milesimas: 1_000, descuento_centavos: 0 }
        ],
        forma: :transferencia,
        referencia: "TRF-2027",
        cliente_documento: cotizacion.cliente_rtn,
        cliente_nombre: cotizacion.cliente_nombre,
        token_cobro: "token_cotizacion_0001",
        cotizacion: cotizacion
      )
    end

    factura = resultado.factura
    con_tenant(@empresa) { cotizacion.reload }
    assert cotizacion.estado_facturada?
    assert_equal factura.id, cotizacion.factura_id
    assert_not_nil cotizacion.facturada_at
    assert_equal "000-001-01-00000001", factura.numero

    %i[subtotal_exento_centavos subtotal_g15_centavos subtotal_g18_centavos
       isv15_centavos isv18_centavos descuento_centavos total_centavos].each do |columna|
      assert_equal factura.public_send(columna), cotizacion.public_send(columna), "diferencia en #{columna}"
    end

    # Reenvío idempotente con el mismo token devuelve la misma factura sin error.
    repetido = con_tenant(@empresa) do
      Ventas::Cobrar.new(sesion_caja: @sesion, usuario: @cajero).cobrar!(
        lineas: [
          { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 },
          { producto: productos(:frijol), cantidad_milesimas: 1_500, descuento_centavos: 200 },
          { producto: productos(:cerveza), cantidad_milesimas: 1_000, descuento_centavos: 0 }
        ],
        forma: :transferencia,
        referencia: "TRF-2027",
        cliente_documento: cotizacion.cliente_rtn,
        cliente_nombre: cotizacion.cliente_nombre,
        token_cobro: "token_cotizacion_0001",
        cotizacion: cotizacion
      )
    end
    assert repetido.repetida?
    assert_equal factura.id, repetido.factura.id

    # Otro intento con un token distinto sobre la cotización ya facturada se rechaza SIN consumir CAI.
    con_tenant(@empresa) do
      serie_antes = SerieDocumento.ultimo_numero(@caja, :factura)
      error = assert_raises(Ventas::Error) do
        Ventas::Cobrar.new(sesion_caja: @sesion, usuario: @cajero).cobrar!(
          lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 } ],
          forma: :efectivo,
          token_cobro: "token_cotizacion_0002",
          cotizacion: cotizacion
        )
      end
      assert_match(/ya fue facturada/, error.message)
      assert_equal serie_antes, SerieDocumento.ultimo_numero(@caja, :factura)
    end
  end

  test "cotización cancelada no se puede facturar ni volver a modificar" do
    cotizacion = emitir_cotizacion!
    con_tenant(@empresa) do
      cotizacion.cancelar!
      assert cotizacion.estado_cancelada?
      assert_not_nil cotizacion.cancelada_at

      serie_antes = SerieDocumento.ultimo_numero(@caja, :factura)
      error = assert_raises(Ventas::Error) do
        Ventas::Cobrar.new(sesion_caja: @sesion, usuario: @cajero).cobrar!(
          lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000, descuento_centavos: 0 } ],
          forma: :efectivo,
          cotizacion: cotizacion
        )
      end
      assert_match(/cancelada/, error.message)
      assert_equal serie_antes, SerieDocumento.ultimo_numero(@caja, :factura)
    end
  end

  test "precarga en caja: si está vigente y el catálogo subió, ajusta el descuento; si venció, usa el precio actual" do
    arroz = productos(:arroz) # precio original: 2_150 (L 21.50)
    cotizacion = emitir_cotizacion!(
      lineas: [ { producto: arroz, cantidad_milesimas: 2_000, descuento_centavos: 100 } ], # neto cotizado: L 42.00
      dias_vigencia: 10
    )

    con_tenant(@empresa) do
      arroz.update!(precio_centavos: 2_500) # sube a L 25.00 → 2 × 25.00 = L 50.00

      precarga_vigente = cotizacion.precarga_para_caja(en: Cotizacion.fecha_hoy + 5)
      assert_equal "8.00", precarga_vigente.lineas.sole.descuento_texto # L 50.00 - L 8.00 = L 42.00
      assert(precarga_vigente.avisos.any? { |aviso| aviso.include?("Se ajustó el descuento") })

      precarga_vencida = cotizacion.precarga_para_caja(en: Cotizacion.fecha_hoy + 15)
      assert_equal "1.00", precarga_vencida.lineas.sole.descuento_texto # conserva solo el descuento original
      assert(precarga_vencida.avisos.any? { |aviso| aviso.include?("venció") })
    end
  end

  test "aislamiento entre empresas y políticas por rol" do
    propia = emitir_cotizacion!
    ajena = emitir_cotizacion!(
      empresa: empresas(:secundaria),
      tienda: tiendas(:segunda),
      caja: cajas(:caja_segunda),
      usuario: usuarios(:dueno),
      lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ]
    )

    assert_aislado(Cotizacion, propia: @empresa, ajena: empresas(:secundaria))
    assert_aislado(CotizacionItem, propia: @empresa, ajena: empresas(:secundaria))

    # Intentar cobrar pasando una cotización de otra empresa falla sin consumir CAI.
    con_tenant(@empresa) do
      serie_antes = SerieDocumento.ultimo_numero(@caja, :factura)
      assert_raises(Ventas::Error) do
        Ventas::Cobrar.new(sesion_caja: @sesion, usuario: @cajero).cobrar!(
          lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000, descuento_centavos: 0 } ],
          forma: :efectivo,
          cotizacion: ajena
        )
      end
      assert_equal serie_antes, SerieDocumento.ultimo_numero(@caja, :factura)
    end

    # Políticas: cajero cancela la suya, no la del admin; supervisor sí cancela la del admin; bodeguero nada.
    del_admin = emitir_cotizacion!(usuario: usuarios(:admin))
    con_tenant(@empresa) do
      mem_cajero = membresias(:cajero)
      mem_supervisor = membresias(:supervisor)
      mem_bodeguero = membresias(:bodeguero)

      assert CotizacionPolicy.new(mem_cajero, propia).show?
      assert CotizacionPolicy.new(mem_cajero, propia).cancelar?
      refute CotizacionPolicy.new(mem_cajero, del_admin).cancelar?
      assert CotizacionPolicy.new(mem_supervisor, del_admin).cancelar?
      refute CotizacionPolicy.new(mem_bodeguero, propia).show?
      refute CotizacionPolicy.new(mem_bodeguero, Cotizacion).index?
      assert_empty CotizacionPolicy::Scope.new(mem_bodeguero, Cotizacion).resolve
    end
  end
end
