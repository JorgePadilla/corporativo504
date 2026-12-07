require "application_system_test_case"

# Recorrido en el navegador: el admin agrega un usuario, una caja y su rango CAI; la plataforma crea una empresa.
class Admin::AdministracionSistemaTest < ApplicationSystemTestCase
  test "el admin agrega un cajero, una caja y su rango CAI" do
    iniciar_sesion(usuarios(:admin))
    click_on "Administración"
    assert_selector "#resumen-admin", text: "Rangos CAI vigentes"
    assert_selector "#avisos-admin", text: "por vencer"

    within("#pestanas-admin") { click_on "Usuarios" }
    click_on "+ Agregar usuario"
    fill_in "Correo", with: "lucia@principal.test"
    fill_in "Nombre", with: "Lucía Cajera"
    assert_no_field "Contraseña"
    select "Cajero", from: "Rol"
    select "Tienda Norte (001)", from: "Tienda"
    click_on "Guardar usuario"
    assert_text "Usuario Lucía Cajera creado: se agregó a la empresa. Le enviamos a lucia@principal.test el enlace"
    assert_selector "#membresias", text: "Lucía Cajera"

    within("#pestanas-admin") { click_on "Cajas" }
    click_on "+ Nueva caja"
    fill_in "Nombre", with: "Caja Norte 2"
    select "Tienda Norte (001)", from: "Tienda"
    fill_in "Punto de emisión", with: "002"
    select "Bodega Norte", from: "Bodega"
    click_on "Guardar caja"
    assert_text "Caja Caja Norte 2 creada (001-002-01)."

    within("#cajas-admin tr", text: "Caja Norte 2") { click_on "Rango CAI" }
    fill_in "CAI", with: "9C0A2D-8E1F47-5B3C9D-6A0B8C-7D4E0F-3A"
    fill_in "Al número", with: "1000"
    fill_in "Fecha límite de emisión", with: Date.current + 365
    click_on "Guardar rango"
    assert_text "Rango CAI de Caja Norte 2 registrado."
    assert_selector "#rangos-cai tr", text: /Caja Norte 2.*1,000.*Vigente/m
  end

  test "la plataforma crea una empresa con su tienda y su primer admin" do
    iniciar_sesion(usuarios(:plataforma))
    assert_text "Consola plataforma"

    click_on "+ Nueva empresa"
    fill_in "Razón social", with: "Librería Morazán, S. de R.L."
    fill_in "Nombre comercial", with: "Librería Morazán"
    click_on "Guardar empresa"
    assert_text "Empresa Librería Morazán, S. de R.L. creada."

    click_on "+ Nueva tienda"
    fill_in "Nombre", with: "Morazán Centro"
    select "Pro", from: "Plan"
    check "Inventario y kardex"
    click_on "Guardar tienda"
    assert_selector "#tiendas-plataforma", text: /Morazán Centro.*Pro.*Inventario y kardex/m

    click_on "+ Crear el primer admin"
    fill_in "Correo", with: "dueno@morazan.hn"
    fill_in "Nombre", with: "Mario Morazán"
    assert_no_field "Contraseña"
    click_on "Crear administrador"
    assert_text "Le enviamos a dueno@morazan.hn el enlace para crear su contraseña"
    assert_selector "#admins-plataforma", text: "Mario Morazán"
  end
end
