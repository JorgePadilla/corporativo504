require "application_system_test_case"

# Modal "¿Es una venta demo?" al cobrar: con el módulo demo de la tienda activo (ACTIVO POR DEFECTO si la llave
# demo falta de tiendas.modulos), COBRAR intercepta el submit y pregunta. Imprimir demo abre el ticket de
# entrenamiento en otra pestaña con la numeración editable y sin registrar nada (el carrito queda intacto);
# Cobrar de verdad sigue el flujo normal de la factura 01. Con la llave demo en false explícito, COBRAR no
# muestra ningún modal.
class PosDemoSistemaTest < ApplicationSystemTestCase
  include PosConsolaLimpia

  setup do
    @caja = cajas(:caja1)
    @modulos_centro = tiendas(:centro).modulos
  end

  teardown do
    # Red de seguridad además de la transacción del test: el módulo demo no debe quedar cambiado para otras pruebas.
    sin_tenant { tiendas(:centro).update_columns(modulos: @modulos_centro) }
  end

  def con_modulos(modulos)
    sin_tenant { tiendas(:centro).update_columns(modulos: modulos) }
  end

  def tocar(etiqueta) = find("button[aria-label='#{etiqueta}']").click

  test "demo activo por defecto: COBRAR pregunta y el demo imprime con la numeración editable sin registrar nada" do
    # Sin la llave demo: activo por defecto (entrenamiento).
    con_modulos({ "inventario" => true, "reportes" => true })
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Arroz Progreso 1 lb"

    click_on "COBRAR L 21.50"
    assert_selector "#demo", text: "¿Es una venta demo?"
    # La numeración arranca con la que usaría la próxima factura real (serie nueva: 1).
    assert_field "pos-demo-numero", with: "1"

    fill_in "pos-demo-numero", with: "120"
    ventana = window_opened_by { click_on "Imprimir demo" }
    within_window(ventana) do
      assert_selector "body[data-impresion='pedida']", visible: :all
      assert_selector "#demo-80mm"
      assert_selector "#demo-numero", text: "000-001-01-00000120"
      # Solo la etiqueta DEMO arriba; el bloque de autorización es el CAI vigente real de la caja (caja1_factura).
      assert_selector "#demo-etiqueta", text: "DEMO"
      rango = cai_rangos(:caja1_factura)
      assert_selector "#autorizacion", text: /CAI: #{Regexp.escape(rango.cai)}/
      assert_selector "#autorizacion", text: /#{rango.rango_inicial} al/
      assert_selector "#autorizacion", text: /#{rango.rango_final}/
      assert_no_selector "#demo-leyenda"
    end
    ventana.close

    # El carrito sigue intacto en la pestaña original, el modal se cerró y no se emitió ninguna factura.
    assert_no_selector "#demo"
    assert_selector "#pos-total", text: "L 21.50"
    assert_equal 0, sin_tenant { Factura.count }
  end

  test "en el modal, Cobrar de verdad sigue el flujo normal de la factura" do
    con_modulos({ "demo" => true })
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Arroz Progreso 1 lb"

    click_on "COBRAR L 21.50"
    assert_selector "#demo", text: "¿Es una venta demo?"
    click_on "Cobrar de verdad"

    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_selector "#venta-lista-numero", text: "000-001-01-00000001"
    assert_equal 1, sin_tenant { Factura.count }
  end

  test "con el módulo demo apagado explícitamente, COBRAR no muestra ningún modal" do
    con_modulos({ "demo" => false })
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Arroz Progreso 1 lb"

    # Con el módulo apagado el modal ni se renderiza.
    assert_no_selector "#demo"
    click_on "COBRAR L 21.50"
    assert_no_selector "#demo"
    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_equal 1, sin_tenant { Factura.count }
  end
end
