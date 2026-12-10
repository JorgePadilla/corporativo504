require "application_system_test_case"

# Flujo completo de un día en Chrome, de punta a punta y por las pantallas de cada frente:
#   cajera: abre la caja (caja) → vende por libra con decimal, con descuento de línea y en efectivo con vuelto (pos)
#           → "Venta lista" → abre la factura de 80 mm (fiscal)
#   supervisor: nota de crédito parcial sobre la factura con RTN (fiscal)
#   cajera: cierra la caja con faltante (caja)
#   admin: el cierre diario muestra las ventas menos la nota de crédito y la diferencia del turno; el reporte de
#          diferencias la muestra por cajero (reportes)
class QaFlujoCompletoTest < ApplicationSystemTestCase
  include PosConsolaLimpia

  setup do
    @caja = cajas(:caja1)
    # La Caja 1 trae un turno abierto en las fixtures: se quita para que la cajera la abra por la pantalla.
    sin_tenant { SesionCaja.where(id: sesiones_caja(:abierta).id).delete_all }
    # El demo está activo por defecto: se apaga explícitamente (sin tocar los demás módulos) para que el cobro
    # siga sin el modal y los reportes del final sigan visibles.
    sin_tenant { tiendas(:centro).update_columns(modulos: tiendas(:centro).modulos.merge("demo" => false)) }
  end

  def tocar(etiqueta) = find("button[aria-label='#{etiqueta}']").click
  def campo(etiqueta) = find("input[aria-label='#{etiqueta}']")

  test "abrir caja, vender, imprimir, nota de crédito, cerrar con faltante y ver los reportes" do
    # --- Cajera: abre la Caja 1 con L 500.00 ---
    iniciar_sesion(usuarios(:cajero))
    click_on "Caja", match: :first
    within("#caja_#{@caja.id}") { click_on "Abrir caja" }
    fill_in "Fondo inicial (L)", with: "500.00"
    click_on "Abrir caja"
    assert_current_path pos_venta_path(@caja)
    assert_selector "h1", text: "Caja 1"
    sesion = turno_abierto(@caja)
    assert_equal 50_000, sesion.fondo_inicial_centavos

    # --- Venta: 2.5 lb de frijol (decimal), 2 arroz con L 3.00 de descuento, cliente con RTN, efectivo con vuelto ---
    tocar "Agregar Frijol rojo (libra)"
    campo("Cantidad de Frijol rojo (libra)").fill_in(with: "2.5\n")
    tocar "Agregar Arroz Progreso 1 lb"
    campo("Cantidad de Arroz Progreso 1 lb").fill_in(with: "2\n")
    within(find("#pos-lineas [data-linea]", text: "Arroz Progreso 1 lb")) { click_on "Descuento" }
    campo("Descuento de Arroz Progreso 1 lb").fill_in(with: "3\t")
    assert_text "Descuento −L 3.00"
    fill_in "RTN o identidad", with: "0501-9005-123499"
    fill_in "Nombre del cliente", with: "Distribuidora del Norte, S.A."
    # 2.5 × L 28.00 + 2 × L 21.50 − L 3.00 = L 70.00 + L 40.00 = L 110.00
    assert_selector "#pos-total", text: "L 110.00"
    fill_in "Efectivo recibido", with: "200"
    assert_selector "#pos-vuelto", text: "L 90.00"
    click_on "COBRAR L 110.00"

    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_selector "#venta-lista-numero", text: "000-001-01-00000001"
    assert_selector "#venta-lista-total", text: "L 110.00"
    assert_selector "#venta-lista-vuelto", text: "L 90.00"
    factura = sin_tenant { Factura.factura.sole }
    assert_equal [ 11_000, "05019005123499" ], [ factura.total_centavos, factura.cliente_rtn ]
    assert_equal [ [ productos(:frijol).id, 2_500, 0 ], [ productos(:arroz).id, 2_000, 300 ] ],
                 sin_tenant { factura.items.order(:id).pluck(:producto_id, :cantidad_milesimas, :descuento_centavos) }

    # --- La factura de 80 mm (se abre en otra ventana y pide la impresión) ---
    impresion = window_opened_by { click_on "Imprimir factura" }
    within_window(impresion) do
      assert_selector "body[data-impresion='pedida']", visible: :all
      within("#documento") { assert_text "FACTURA" }
      within("#documento") { assert_text "No. 000-001-01-00000001" }
      within("#cliente") { assert_text "RTN: 0501-9005-123499" }
      within "#detalle" do
        assert_text "2.5 x 28.00"
        assert_text "Descuento: -3.00"
      end
      within("#resumen") { assert_text "TOTAL: L 110.00" }
      within("#pagos") { assert_text "Vuelto:" }
    end
    impresion.close
    click_on "Nueva venta"
    assert_no_selector "#venta-lista"
    cerrar_sesion

    # --- Supervisor: nota de crédito parcial (1 de los 2 arroz) con RTN, devuelta en efectivo en la Caja 1 ---
    iniciar_sesion(usuarios(:supervisor))
    visit fiscal_notas_credito_path
    within("#facturas-para-nota") { click_on "Devolver" }
    fill_in "Devolver Arroz Progreso 1 lb", with: "1"
    fill_in "Motivo de la nota de crédito", with: "Bolsa rota"
    assert_select "Caja donde se emite", selected: "Caja 1 · Tienda Centro (turno de María Cajera)"
    click_on "Emitir nota de crédito"
    # L 21.50 menos la mitad del descuento de la línea (L 1.50) = L 20.00
    assert_text "Nota de crédito 000-001-06-00000001 emitida por L 20.00"
    nota = sin_tenant { Factura.nota_credito.sole }
    assert_equal [ factura.id, 2_000 ], [ nota.factura_referencia_id, nota.total_centavos ]
    cerrar_sesion

    # --- Cajera: cierre con faltante. Esperado: L 500.00 + L 110.00 − L 20.00 = L 590.00; cuenta L 585.00 ---
    iniciar_sesion(usuarios(:cajero))
    visit caja_cierre_path(sesion)
    assert_no_selector "#efectivo-esperado" # conteo a ciegas
    fill_in "conteo_50000", with: "1"
    fill_in "conteo_5000", with: "1"
    fill_in "conteo_2000", with: "1"
    fill_in "conteo_1000", with: "1"
    fill_in "conteo_500", with: "1"
    assert_selector "#efectivo-contado", text: "L 585.00"
    accept_confirm { click_on "Cerrar caja" }
    assert_text "Faltante de L 5.00"
    assert_equal [ 59_000, 58_500, -500 ],
                 sin_tenant { sesion.reload.slice(:efectivo_esperado_centavos, :efectivo_contado_centavos, :diferencia_centavos).values }
    cerrar_sesion

    # --- Admin: cierre diario (ventas menos la nota de crédito) y diferencias por cajero ---
    iniciar_sesion(usuarios(:admin))
    click_on "Reportes"
    assert_selector "h1", text: "Cierre diario"
    assert_selector "#total-facturas", text: "L 110.00"
    assert_selector "#total-notas-credito", text: "-L 20.00"
    assert_selector "#neto-periodo", text: "L 90.00"
    within("#turnos tbody tr", text: "María Cajera") do
      assert_text "L 590.00"
      assert_text "L 585.00"
      assert_text "-L 5.00"
    end

    within("#pestanas-reportes") { click_on "Diferencias de caja" }
    assert_selector "h1", text: "Diferencias de caja"
    within("#por-cajero tbody") do
      assert_selector "tr", count: 1
      assert_selector "tr", text: /María Cajera\s*1\s*-L 5\.00\s*L 0\.00\s*-L 5\.00/
    end
    assert_empty errores_de_consola
  end
end
