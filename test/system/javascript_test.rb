require "application_system_test_case"

# Flowbite (bundle de Turbo) y la app cargan sin errores de JavaScript; ModalComponent depende de Flowbite.
class JavascriptTest < ApplicationSystemTestCase
  test "Flowbite carga y la consola no tiene errores" do
    iniciar_sesion(usuarios(:admin))

    assert page.evaluate_script("typeof window.initFlowbite === 'function' || typeof window.Flowbite === 'object'"),
           "Flowbite no se cargó"
    severos = page.driver.browser.logs.get(:browser).select { |entrada| entrada.level == "SEVERE" }
    assert_empty severos.map(&:message)
  end
end
