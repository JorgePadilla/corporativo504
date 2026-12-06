require "application_system_test_case"

# SesionHelper::Sistema falla si el login se rechaza (no sigue en la pantalla de entrada).
class AyudantesDeSistemaTest < ApplicationSystemTestCase
  test "iniciar_sesion falla cuando el login se rechaza" do
    falla = assert_raises(Minitest::Assertion) { iniciar_sesion(usuarios(:desactivado)) }

    assert_match(/no se pudo iniciar sesión/i, falla.message)
    assert_current_path new_session_path
  end

  test "assert_respuesta_aislada en la pantalla de entrada falla" do
    visit new_session_path

    falla = assert_raises(Minitest::Assertion) { assert_respuesta_aislada("cualquier cosa") }
    assert_match(/pantalla|página es la de entrada/, falla.message)
  end
end
