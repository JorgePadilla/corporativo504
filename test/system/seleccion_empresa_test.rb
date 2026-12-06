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
    within("nav[aria-label=Principal]") { assert_no_link "Administración" } # cajero en la segunda

    click_on "Cambiar empresa"
    within("#empresas") { click_on "Pulpería La Principal" }
    assert_selector "#empresa-activa", text: "Pulpería La Principal"
    within("nav[aria-label=Principal]") { assert_link "Administración" } # admin en la principal
  end

  test "con una sola empresa entra directo" do
    iniciar_sesion(usuarios(:cajero))

    assert_selector "#empresa-activa", text: "Pulpería La Principal"
    # Con el menú plegado el texto de los enlaces se oculta: assert_link los encuentra por su aria-label.
    within("nav[aria-label=Principal]") do
      assert_link "Punto de venta"
      assert_no_link "Reportes"
    end
  end
end
