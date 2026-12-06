require "test_helper"

# Criterio de docs/PLAN.md:
#   Caja: Apertura, ventas, gastos y cierre → Efectivo esperado = fondo + ventas en efectivo + entradas − salidas
class CuadreDeCajaTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @caja = cajas(:caja2) # sin turno abierto en las fixtures
  end

  test "apertura, ventas, entradas, gastos y cierre: esperado = fondo + efectivo + entradas − salidas" do
    iniciar_sesion(usuarios(:cajero))

    # Apertura con fondo de L 1,000.00
    get caja_abrir_path(@caja)
    assert_response :success
    post caja_abrir_path(@caja), params: { apertura: { fondo_inicial: "1,000.00" } }
    sesion = turno_abierto(@caja)
    assert_redirected_to destino_al_abrir(sesion)
    assert_equal 100_000, sesion.fondo_inicial_centavos
    assert_equal usuarios(:cajero), sesion.usuario

    # Ventas (precios con ISV incluido: el total es la suma de los precios de góndola)
    venta!(sesion, :efectivo, [ { producto: productos(:arroz), cantidad_milesimas: 2000 } ])   # L 43.00
    venta!(sesion, :efectivo, [ { producto: productos(:frijol), cantidad_milesimas: 1500 } ])  # L 42.00
    venta!(sesion, :tarjeta, [ { producto: productos(:cerveza), cantidad_milesimas: 1000 } ])  # L 30.00 (no es efectivo)
    venta!(sesion, :efectivo, [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ], estado: :anulada) # no cuenta

    # Entradas y salidas (gastos) con motivo
    post caja_movimientos_path(sesion), params: { movimiento: { tipo: "entrada", monto: "350.00", motivo: "Abono de cliente" } }
    assert_redirected_to caja_sesion_path(sesion)
    post caja_movimientos_path(sesion), params: { movimiento: { tipo: "salida", monto: "250", motivo: "Compra de hielo" } }
    post caja_movimientos_path(sesion), params: { movimiento: { tipo: "salida", monto: "100.50", motivo: "Pago de agua" } }
    assert_equal 3, con_tenant(@empresa) { sesion.movimientos_caja.count }

    # 1,000.00 + (43.00 + 42.00) + 350.00 − (250.00 + 100.50) = 1,084.50
    esperado = 100_000 + 4_300 + 4_200 + 35_000 - 25_000 - 10_050
    assert_equal 108_450, esperado
    con_tenant(@empresa) do
      cuadre = CierreSesion.find(sesion.id)
      assert_equal 8_500, cuadre.efectivo
      assert_equal 3_000, cuadre.tarjeta
      assert_equal esperado, cuadre.efectivo_esperado_calculado_centavos
    end

    # El supervisor ve el cuadre completo antes del cierre
    cerrar_sesion
    iniciar_sesion(usuarios(:supervisor))
    get caja_cierre_path(sesion)
    assert_response :success
    assert_select "#efectivo-esperado", "L 1,084.50"
    assert_select "#cuadre", text: /L 85\.00/  # ventas en efectivo
    cerrar_sesion

    # Cierre por la cajera: 2 × L 500 + 4 × L 20 + 4 × L 1 + 1 × 50 ¢ = L 1,084.50
    iniciar_sesion(usuarios(:cajero))
    post caja_cierre_path(sesion), params: conteo_params({ 50_000 => 2, 2_000 => 4, 100 => 4, 50 => 1 }, notas: "Sin novedad")
    assert_redirected_to caja_sesion_path(sesion)
    follow_redirect!
    assert_select "#diferencia", text: /Caja cuadrada/

    sesion.reload
    refute sesion.abierta?
    assert_equal esperado, sesion.efectivo_esperado_centavos
    assert_equal 108_450, sesion.efectivo_contado_centavos
    assert_equal 0, sesion.diferencia_centavos
    assert_equal "Sin novedad", sesion.notas
    con_tenant(@empresa) do
      cierre = CierreSesion.find(sesion.id)
      assert_equal esperado, cierre.efectivo_esperado_guardado_centavos
      assert_equal 0, cierre.diferencia_centavos
    end

    # Cerrado: ya no se registran movimientos ni se vuelve a cerrar
    post caja_movimientos_path(sesion), params: { movimiento: { tipo: "salida", monto: "10", motivo: "Tarde" } }
    assert_equal 3, con_tenant(@empresa) { sesion.movimientos_caja.count }
    post caja_cierre_path(sesion), params: conteo_params({ 100 => 1 })
    assert_equal 108_450, sesion.reload.efectivo_contado_centavos
  end

  test "una devolución en efectivo (nota de crédito) resta del esperado" do
    sesion = sesiones_caja(:abierta) # caja1, fondo L 500.00
    factura = venta!(sesion, :efectivo, [ { producto: productos(:cerveza), cantidad_milesimas: 2000 } ]) # L 60.00
    crear_documento!(sesion: sesion, tipo: :nota_credito, referencia: factura,
                     lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 1000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ]) # devuelve L 30.00

    iniciar_sesion(usuarios(:supervisor))
    get caja_cierre_path(sesion)
    assert_select "#efectivo-esperado", "L 530.00"

    post caja_cierre_path(sesion), params: conteo_params({ 50_000 => 1, 2_000 => 1, 1_000 => 1 })
    assert_equal 53_000, sesion.reload.efectivo_esperado_centavos
    assert_equal 0, sesion.diferencia_centavos
  end
end
