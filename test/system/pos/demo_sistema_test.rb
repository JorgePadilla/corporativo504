require "application_system_test_case"

# Modal "¿Es una venta demo?" al cobrar: con el módulo demo de la tienda activo (apagado por defecto; solo la
# consola plataforma lo enciende), COBRAR intercepta el submit y pregunta. El checkbox "Es demo (entrenamiento)"
# muestra la numeración editable; con él marcado, el botón Imprimir abre el ticket de entrenamiento en otra
# pestaña sin registrar nada (el carrito queda intacto). Sin marcar el checkbox, Imprimir sigue el flujo normal
# de la factura 01. Con la llave demo en false explícito, COBRAR no muestra ningún modal.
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
    # Merge, no reemplazo: no borra las llaves existentes (ni las que se agreguen en el futuro).
    sin_tenant { tiendas(:centro).update_columns(modulos: tiendas(:centro).modulos.merge(modulos)) }
  end

  def tocar(etiqueta) = find("button[aria-label='#{etiqueta}']").click

  test "demo encendido: marcar el checkbox muestra la numeración y Imprimir emite el ticket demo sin registrar nada" do
    con_modulos({ "inventario" => true, "reportes" => true, "demo" => true })
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Arroz Progreso 1 lb"

    click_on "COBRAR L 21.50"
    assert_selector "#demo", text: "¿Es una venta demo?"
    # El foco queda en el checkbox al abrir (a11y mínima).
    assert_equal "pos-demo-check", page.evaluate_script("document.activeElement.id")
    # La numeración arranca oculta y se muestra solo al marcar el checkbox.
    assert_selector "#pos-demo-numero", visible: :hidden
    check "pos-demo-check"
    # Y arranca con la que usaría la próxima factura real (serie nueva: 1).
    assert_field "pos-demo-numero", with: "1"

    fill_in "pos-demo-numero", with: "120"
    ventana = window_opened_by { click_on "Imprimir" }
    within_window(ventana) do
      assert_selector "body[data-impresion='pedida']", visible: :all
      assert_selector "#demo-80mm"
      assert_selector "#demo-numero", text: "000-001-01-00000120"
      # Solo la etiqueta DEMO arriba; el bloque de autorización es el CAI vigente real de la caja (caja1_factura).
      # assert_selector "#demo-etiqueta", text: "DEMO"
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

    # Al volver a abrir el modal arranca limpio: checkbox sin marcar, numeración oculta y el número del servidor.
    click_on "COBRAR L 21.50"
    assert_selector "#demo", text: "¿Es una venta demo?"
    assert_field "pos-demo-check", checked: false
    assert_selector "#pos-demo-numero", visible: :hidden
    check "pos-demo-check"
    assert_field "pos-demo-numero", with: "1"

    # El modal cierra con la X (data-modal-hide, cableado por Flowbite al crear la instancia) y con Escape.
    within("#demo") { find("button", text: "Cerrar").click }
    assert_no_selector "#demo"
    click_on "COBRAR L 21.50"
    assert_selector "#demo", text: "¿Es una venta demo?"
    find("#demo").send_keys(:escape)
    assert_no_selector "#demo"
  end

  test "con demo activo por defecto, Guardar cotización guarda la cotización sin modal ni factura" do
    # Sin la llave demo: activo por defecto, pero el intercept demo solo aplica a COBRAR; el submit de
    # "Guardar cotización" (submitter distinto) debe seguir su curso normal sin modal.
    con_modulos({ "inventario" => true, "reportes" => true })
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Arroz Progreso 1 lb"

    click_on "Guardar cotización (sin CAI)"

    assert_no_selector "#demo", text: "¿Es una venta demo?"
    assert_selector "#cotizacion-lista-titulo", text: "Cotización guardada"
    assert_selector "#cotizacion-lista-numero", text: "COT-000001"
    assert_equal 1, sin_tenant { Cotizacion.count }
    assert_equal 0, sin_tenant { Factura.count }
  end

  test "en el modal, Imprimir sin marcar el checkbox sigue el flujo normal de la factura" do
    con_modulos({ "demo" => true })
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Arroz Progreso 1 lb"

    click_on "COBRAR L 21.50"
    assert_selector "#demo", text: "¿Es una venta demo?"
    click_on "Imprimir"

    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_selector "#venta-lista-numero", text: "000-001-01-00000001"
    assert_equal 1, sin_tenant { Factura.count }
  end

  test "sin la llave demo (apagado por defecto), COBRAR no muestra ningún modal" do
    sin_tenant { tiendas(:centro).update_columns(modulos: tiendas(:centro).modulos.except("demo")) }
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
