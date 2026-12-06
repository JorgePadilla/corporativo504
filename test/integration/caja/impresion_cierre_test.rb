require "test_helper"

# Impresión del cierre en 80 mm (layout print, negro sobre blanco).
class ImpresionCierreTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
    venta!(@sesion, :efectivo, [ { producto: productos(:arroz), cantidad_milesimas: 2000 } ]) # L 43.00
    con_tenant(@empresa) do
      MovimientoCaja.registrar!(sesion_caja: @sesion, tipo: :salida, monto_centavos: 2_500, motivo: "Compra de hielo",
                                usuario: usuarios(:cajero))
    end
  end

  test "turno abierto: corte parcial con el esperado en vivo" do
    iniciar_sesion(usuarios(:supervisor))
    get caja_imprimir_cierre_path(@sesion)

    assert_response :success
    assert_select "nav", count: 0 # layout print, sin menú
    assert_match "80mm", response.body
    assert_match "CORTE PARCIAL", response.body
    assert_select "#cuadre-impreso tr", text: /Efectivo esperado\s*L 518\.00/
  end

  test "turno cerrado: lo guardado al cerrar, con resultado y movimientos" do
    con_tenant(@empresa) { @sesion.cerrar!(efectivo_contado_centavos: 51_000, notas: "Faltó cambio") }
    iniciar_sesion(usuarios(:supervisor))
    get caja_imprimir_cierre_path(@sesion)

    assert_response :success
    assert_match "CIERRE DE CAJA", response.body
    assert_select "#cuadre-impreso tr", text: /Efectivo esperado\s*L 518\.00/
    assert_select "#cuadre-impreso tr", text: /Efectivo contado\s*L 510\.00/
    assert_select "#cuadre-impreso tr", text: /Faltante\s*-L 8\.00/
    assert_match "Compra de hielo", response.body
    assert_match "Faltó cambio", response.body
    assert_match "000-001-01-00000001", response.body
  end

  test "la cajera imprime su cierre sin cifras de ventas ni esperado" do
    con_tenant(@empresa) { @sesion.cerrar!(efectivo_contado_centavos: 51_800) }
    iniciar_sesion(usuarios(:cajero))
    get caja_imprimir_cierre_path(@sesion)

    assert_response :success
    assert_select "#cuadre-impreso tr", text: /Efectivo contado\s*L 518\.00/
    assert_select "#cuadre-impreso tr", text: /Caja cuadrada\s*L 0\.00/
    assert_no_match "Efectivo esperado", response.body
    assert_no_match "Ventas del turno", response.body
  end
end
