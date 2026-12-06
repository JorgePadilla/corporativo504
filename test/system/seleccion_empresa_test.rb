require "application_system_test_case"

class SeleccionEmpresaTest < ApplicationSystemTestCase
  test "el dueño escoge empresa después del login y puede cambiarla" do
    visit new_session_path
    fill_in "Correo", with: usuarios(:dueno).email
    fill_in "Contraseña", with: SesionHelper::CLAVE
    click_on "Entrar"

    assert_text "Escoja la empresa"
    assert_text "Pulpería La Principal"
    assert_text "Ferretería La Segunda"

    within("#empresas") { click_on "Ferretería La Segunda" }
    assert_selector "#empresa-activa", text: "Ferretería La Segunda"
    assert_no_selector "nav a", text: "Administración" # cajero en la segunda

    click_on "Cambiar empresa"
    within("#empresas") { click_on "Pulpería La Principal" }
    assert_selector "#empresa-activa", text: "Pulpería La Principal"
    assert_selector "nav a", text: "Administración"   # admin en la principal
  end

  test "con una sola empresa entra directo" do
    iniciar_sesion(usuarios(:cajero))

    assert_selector "#empresa-activa", text: "Pulpería La Principal"
    assert_selector "nav a", text: "Punto de venta"
    assert_no_selector "nav a", text: "Reportes"
  end
end
