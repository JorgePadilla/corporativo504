require "test_helper"

# Los ayudantes congelados de test/support (SesionHelper y TenantHelper) fallan en voz alta:
# una prueba nunca sigue sin sesión ni pasa en vacío sobre una página que no muestra nada.
class AyudantesDePruebaTest < ActionDispatch::IntegrationTest
  test "iniciar_sesion falla cuando el login se rechaza" do
    falla = assert_raises(Minitest::Assertion) { iniciar_sesion(usuarios(:desactivado)) }

    assert_match(/no se pudo iniciar sesión/i, falla.message)
    assert_nil cookies[:session_id].presence
  end

  test "iniciar_sesion deja la cookie de sesión cuando el login funciona" do
    iniciar_sesion(usuarios(:cajero))

    assert cookies[:session_id].present?
    get root_path
    assert_response :success
  end

  test "assert_respuesta_aislada exige una respuesta 2xx" do
    get root_path # sin sesión: 302 al login
    assert_response :redirect

    falla = assert_raises(Minitest::Assertion) { assert_respuesta_aislada(empresas(:secundaria).nombre_visible) }
    assert_match(/necesita una respuesta 2xx; fue 302/, falla.message)
  end

  test "assert_respuesta_aislada ve textos con & y ' aunque el HTML los escape" do
    sin_tenant { empresas(:secundaria).update!(nombre_comercial: "Tom & Jerry's") }
    iniciar_sesion(usuarios(:cajero_segunda))
    get root_path
    assert_response :success
    assert_select "#empresa-activa", "Tom & Jerry's"
    refute_includes response.body, "Tom & Jerry's" # en el HTML va escapado

    falla = assert_raises(Minitest::Assertion) { assert_respuesta_aislada("Tom & Jerry's") }
    assert_match(/dato de otra empresa/, falla.message)
  end

  test "assert_respuesta_aislada pasa cuando la página no muestra el texto" do
    iniciar_sesion(usuarios(:cajero_segunda))
    get root_path

    assert_respuesta_aislada(empresas(:principal).nombre_visible, tiendas(:centro).nombre)
  end
end
