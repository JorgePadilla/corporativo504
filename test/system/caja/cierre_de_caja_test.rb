require "application_system_test_case"

class CierreDeCajaTest < ApplicationSystemTestCase
  test "el supervisor abre la caja, registra un gasto y cierra con el conteo en vivo" do
    iniciar_sesion(usuarios(:supervisor))
    click_on "Caja", match: :first

    within("#caja_#{cajas(:caja2).id}") { click_on "Abrir caja" }
    fill_in "Fondo inicial (L)", with: "500.00"
    click_on "Abrir caja"
    assert_no_current_path caja_abrir_path(cajas(:caja2)) # va a la venta (pos) o al turno

    sesion = turno_abierto(cajas(:caja2))
    venta!(sesion, :efectivo, [ { producto: productos(:cerveza), cantidad_milesimas: 1000 } ]) # L 30.00

    visit caja_sesion_path(sesion)
    within("#nuevo-movimiento") do
      choose "Salida", allow_label_click: true
      fill_in "Monto", with: "20.50"
      fill_in "Motivo", with: "Compra de hielo"
      click_on "Registrar"
    end
    assert_text "Salida de L 20.50 registrada."
    within("#movimientos") { assert_text "Compra de hielo" }

    click_on "Cerrar caja"
    # 500.00 + 30.00 − 20.50 = 509.50
    assert_selector "#efectivo-esperado", text: "L 509.50"

    fill_in "conteo_50000", with: "1"
    assert_selector "#efectivo-contado", text: "L 500.00"
    within("#diferencia-en-vivo") { assert_text "Faltante" }
    within("#diferencia-en-vivo") { assert_text "-L 9.50" }

    fill_in "conteo_500", with: "1"
    fill_in "conteo_200", with: "2"
    fill_in "conteo_50", with: "1"
    assert_selector "#efectivo-contado", text: "L 509.50"
    within("#diferencia-en-vivo") { assert_text "Caja cuadrada" }

    fill_in "notas", with: "Todo en orden"
    accept_confirm { click_on "Cerrar caja" }

    assert_text "Caja 2 cerrada. Caja cuadrada."
    within("#diferencia") { assert_text "Caja cuadrada" }
    assert_equal 0, sesion.reload.diferencia_centavos
    assert_equal 50_950, sesion.efectivo_contado_centavos
  end

  test "la cajera cuenta a ciegas y el supervisor aprueba el faltante" do
    iniciar_sesion(usuarios(:cajero))
    visit caja_cierre_path(sesiones_caja(:abierta))

    assert_no_selector "#efectivo-esperado"
    fill_in "conteo_20000", with: "2"
    assert_selector "#efectivo-contado", text: "L 400.00"
    accept_confirm { click_on "Cerrar caja" }
    assert_text "Faltante de L 100.00"
    cerrar_sesion

    iniciar_sesion(usuarios(:supervisor))
    visit caja_root_path
    within("#por-aprobar") do
      assert_text "María Cajera"
      click_on "Aprobar diferencia"
    end
    assert_text "Faltante de Caja 1 aprobado."
    assert_no_selector "#por-aprobar"
    within("#cierres") { assert_text "Faltante aprobado por Sergio Supervisor" }
  end
end
