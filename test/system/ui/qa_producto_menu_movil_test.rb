require "application_system_test_case"

# En un teléfono (390 px) el menú lateral es `hidden md:flex` y no hay otro: la cajera no puede ir a Caja ni salir.
# (Requiere el CSS de Tailwind compilado: bin/rails tailwindcss:build, que bin/rails test hace solo.)
class QaProductoMenuMovilTest < ApplicationSystemTestCase
  test "en un teléfono la cajera tiene menú y puede salir" do
    iniciar_sesion(usuarios(:cajero))
    page.driver.browser.manage.window.resize_to(390, 844)
    visit pos_venta_path(cajas(:caja1))
    assert_selector "h1", text: "Caja 1"

    assert_button "Salir", visible: true # hoy: solo existe dentro del <nav> oculto
    assert_link "Caja", visible: true
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1000)
  end
end
