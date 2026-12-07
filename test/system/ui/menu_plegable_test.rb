require "application_system_test_case"

# Menú lateral plegable (ui--menu): desde md arranca con solo los íconos, se abre encima del contenido con el mouse,
# se pliega al navegar y "Fijar menú" lo deja abierto (cookie menu_fijo, también después de recargar).
class MenuPlegableTest < ApplicationSystemTestCase
  def menu = find("nav[aria-label=Principal]")

  test "plegado muestra los íconos, se abre con el mouse y se pliega al salir y al navegar" do
    iniciar_sesion(usuarios(:admin))
    assert_selector "nav[aria-label=Principal][data-plegado=true]"
    assert_no_selector "#usuario-actual" # el texto se oculta; el nombre de cada enlace queda en aria-label
    assert_selector "nav[aria-label=Principal] a[aria-label='Inventario']"
    assert_selector "nav[aria-label=Principal] button[aria-label='Salir']"

    menu.hover
    assert_selector "nav[aria-label=Principal][data-plegado=false]"
    assert_selector "#usuario-actual", text: usuarios(:admin).nombre

    find("main").hover
    assert_selector "nav[aria-label=Principal][data-plegado=true]"

    within(menu) { click_on "Inventario" }
    assert_selector "h1", text: "Productos"
    assert_selector "nav[aria-label=Principal][data-plegado=true]" # la página nueva no queda tapada por el menú
    within("#menu-inventario") { click_on "Existencias" }
    assert_current_path inventario_existencias_path
    assert_empty errores_de_consola_del_navegador
  end

  test "fijar menú lo deja abierto, se recuerda al recargar y al soltarlo se vuelve a plegar" do
    iniciar_sesion(usuarios(:admin))
    menu.hover
    click_on "Fijar menú"
    assert_selector "nav[aria-label=Principal][data-fijo=true][data-plegado=false]"
    assert_equal "1", page.driver.browser.manage.cookie_named("menu_fijo")[:value]

    find("main").hover
    visit inventario_root_path
    assert_selector "nav[aria-label=Principal][data-fijo=true][data-plegado=false]"
    assert_selector "#usuario-actual", text: usuarios(:admin).nombre

    menu.hover
    click_on "Soltar menú"
    find("main").hover
    assert_selector "nav[aria-label=Principal][data-fijo=false][data-plegado=true]"
    visit inventario_root_path
    assert_selector "nav[aria-label=Principal][data-plegado=true]"
  end

  test "en el teléfono el menú sigue siendo la barra de arriba, con el texto a la vista" do
    iniciar_sesion(usuarios(:cajero))
    page.driver.browser.manage.window.resize_to(390, 844)
    visit root_path
    assert_link "Caja", visible: true
    assert_button "Salir", visible: true
    assert_selector "#usuario-actual", visible: true
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1000)
  end
end
