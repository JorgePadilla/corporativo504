require "application_system_test_case"

# SesionHelper::Sistema falla si el login se rechaza (no sigue en la pantalla de entrada).
class AyudantesDeSistemaTest < ApplicationSystemTestCase
  test "iniciar_sesion falla cuando el login se rechaza" do
    falla = assert_raises(Minitest::Assertion) { iniciar_sesion(usuarios(:desactivado)) }

    assert_match(/no se pudo iniciar sesión/i, falla.message)
    assert_current_path new_session_path
  end

  test "Capybara encuentra por aria-label (botón de solo ícono)" do
    assert Capybara.enable_aria_label
    visit new_session_path

    click_on "Mostrar contraseña" # el botón no tiene texto: solo su aria-label
    assert_button "Ocultar contraseña" # también por aria-label
    assert_selector "input[name=password][type=text]"
  end

  test "la consola del navegador se lee y se vacía; cada prueba empieza con ella vacía" do
    visit new_session_path
    assert_empty errores_de_consola_del_navegador, "el setup vacía lo que dejó la prueba anterior"

    page.execute_script("console.error('prueba-de-consola-504')")
    assert_equal 1, errores_de_consola_del_navegador.grep(/prueba-de-consola-504/).size
    assert_empty errores_de_consola_del_navegador, "la lectura vacía la consola"

    page.execute_script("console.error('otro-error-504')") # lo descarta el setup de la siguiente prueba
  end

  test "assert_respuesta_aislada en la pantalla de entrada falla" do
    visit new_session_path

    falla = assert_raises(Minitest::Assertion) { assert_respuesta_aislada("cualquier cosa") }
    assert_match(/pantalla|página es la de entrada/, falla.message)
  end
end
