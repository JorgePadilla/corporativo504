require "application_system_test_case"

# Regresión: el cobro rechazado (422) de la venta de más de L 10,000 deja un SEVERE en la consola de Chrome.
# La prueba siguiente debe arrancar con la consola limpia (bin/qa falló en JavascriptTest según la semilla).
# Las dos pruebas corren en orden: la primera ensucia la consola y la segunda la revisa.
class PosConsolaLimpiaTest < ApplicationSystemTestCase
  include PosConsolaLimpia
  i_suck_and_my_tests_are_order_dependent!

  setup do
    # El demo está activo por defecto: se apaga explícitamente (sin tocar los demás módulos) para que el cobro
    # rechazado siga sin el modal.
    sin_tenant { tiendas(:centro).update_columns(modulos: tiendas(:centro).modulos.merge("demo" => false)) }
  end

  test "1 un cobro rechazado por la regla de L 10,000 deja un 422 en la consola" do
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(cajas(:caja1))
    find("button[aria-label='Agregar Cerveza Salva Vida 355 ml']").click
    find("input[aria-label='Cantidad de Cerveza Salva Vida 355 ml']").fill_in(with: "340\n")
    click_on "COBRAR L 10,200.00"
    assert_selector "#alert", text: "ingrese el nombre y el número de identidad"
  end

  test "2 la prueba siguiente arranca con la consola del navegador limpia" do
    iniciar_sesion(usuarios(:admin))
    assert_empty errores_de_consola
  end
end
