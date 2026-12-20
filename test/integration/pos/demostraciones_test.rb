require "test_helper"

# Impresión del ticket demo de entrenamiento (GET /pos/cajas/:caja_id/demo): replica la factura de 80 mm con el
# correlativo completo de la caja y su bloque de CAI real, pero no modifica CAI, series, kardex, pagos ni ninguna tabla.
class PosDemostracionesTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @caja = cajas(:caja1)
    @modulos_centro = tiendas(:centro).modulos
  end

  teardown do
    # Red de seguridad además de la transacción del test: el módulo demo no debe quedar activo para otras pruebas.
    sin_tenant { tiendas(:centro).update_columns(modulos: @modulos_centro) }
  end

  def con_demo(activo)
    con_tenant(@empresa) { tiendas(:centro).update!(modulos: { "demo" => activo }) }
  end

  # Encendido por la consola plataforma junto con los módulos del plan (apagado por defecto).
  def con_demo_por_defecto
    con_tenant(@empresa) { tiendas(:centro).update!(modulos: { "inventario" => true, "reportes" => true, "demo" => true }) }
  end

  def lineas_demo(producto = productos(:arroz))
    [ { producto_id: producto.id, cantidad: "2", descuento: "" } ]
  end

  test "imprime demo con el bloque de CAI de la caja y sin tocar series, kardex ni pagos" do
    con_demo_por_defecto
    iniciar_sesion(usuarios(:cajero), empresa: @empresa)
    serie_antes = sin_tenant { series_documento(:caja1_factura).reload.ultimo_numero }
    conteos_antes = sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] }

    get pos_caja_demo_path(@caja), params: { numero_demo: "120", lineas: lineas_demo }

    assert_response :success
    assert_select "#demo-80mm"
    # assert_select "#demo-etiqueta", "DEMO"
    assert_select "#demo-numero", "000-001-01-00000120"
    # El bloque de autorización es el CAI vigente real de la caja (fixture caja1_factura), igual que la factura.
    rango = cai_rangos(:caja1_factura)
    assert_select "#autorizacion", /CAI: #{Regexp.escape(rango.cai)}/
    assert_select "#autorizacion", /Rango autorizado/
    assert_select "#autorizacion", /#{rango.rango_inicial} al/
    assert_select "#autorizacion", /#{rango.rango_final}/
    assert_select "#autorizacion", /Fecha límite de emisión: #{rango.fecha_limite.strftime("%d/%m/%Y")}/
    assert_select "#demo-leyenda", count: 0
    assert_select "#total-en-letras", /CUARENTA Y TRES LEMPIRAS/
    assert_select "#total", "L 43.00"
    # El pie es idéntico al de la factura: destino de los ejemplares y, sin oferta mixta, sin leyenda de crédito.
    assert_select "#destino-ejemplares", "Original: Cliente"
    assert_select "#pie", /Copia: Obligado tributario emisor/
    assert_select "#pie", count: 0, text: /crédito fiscal/
    assert_equal conteos_antes, sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] },
                 "el demo no emite facturas, no registra pagos ni mueve kardex"
    assert_equal serie_antes, sin_tenant { series_documento(:caja1_factura).reload.ultimo_numero },
                 "el demo no avanza el correlativo del CAI"
  end

  test "el pie replica la factura con oferta mixta: leyenda de crédito fiscal y destino de los ejemplares" do
    con_demo_por_defecto
    iniciar_sesion(usuarios(:cajero), empresa: @empresa)

    get pos_caja_demo_path(@caja), params: {
      numero_demo: "1",
      lineas: [ { producto_id: productos(:arroz).id, cantidad: "2", descuento: "" },
                { producto_id: productos(:frijol).id, cantidad: "1", descuento: "" } ]
    }

    assert_response :success
    # Art. 11 num. 3 igual que la factura real: con gravados y exentos mezclados, solo lo gravado sustenta
    # crédito fiscal (arroz 15% + frijol exento → base de crédito L 37.39).
    assert_select "#pie", /Esta factura sustenta crédito fiscal únicamente por las ventas gravadas: L 37.39 \(Art. 11 num. 3\)\./
    assert_select "#destino-ejemplares", "Original: Cliente"
    assert_select "#pie", /Copia: Obligado tributario emisor/
  end

  test "sin el módulo demo la ruta niega el acceso" do
    con_demo(false)
    iniciar_sesion(usuarios(:cajero), empresa: @empresa)

    get pos_caja_demo_path(@caja), params: { numero_demo: "1", lineas: lineas_demo }

    assert_response :forbidden
  end

  test "sin número rechaza con mensaje y vuelve a la venta" do
    con_demo_por_defecto
    iniciar_sesion(usuarios(:cajero), empresa: @empresa)

    get pos_caja_demo_path(@caja), params: { lineas: lineas_demo }

    assert_redirected_to pos_venta_path(@caja)
    follow_redirect!
    assert_select "#alert", /número del ticket demo/
  end

  test "un producto de otra empresa se rechaza (aislamiento)" do
    con_demo_por_defecto
    iniciar_sesion(usuarios(:cajero), empresa: @empresa)

    # clavos es de la empresa secundaria: bajo el tenant principal el producto no existe.
    get pos_caja_demo_path(@caja), params: { numero_demo: "1", lineas: lineas_demo(productos(:clavos)) }

    assert_redirected_to pos_venta_path(@caja)
  end

  test "el bodeguero no imprime demos aunque la tienda tenga el módulo" do
    con_demo(true)
    iniciar_sesion(usuarios(:bodeguero), empresa: @empresa)

    get pos_caja_demo_path(@caja), params: { numero_demo: "1", lineas: lineas_demo }

    assert_response :forbidden
  end
end
