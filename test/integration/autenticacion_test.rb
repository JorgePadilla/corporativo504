require "test_helper"

class AutenticacionTest < ActionDispatch::IntegrationTest
  test "sin sesión, toda página manda al login" do
    get root_path
    assert_redirected_to new_session_path

    get pos_root_path
    assert_redirected_to new_session_path
  end

  test "login con una sola membresía entra directo al panel" do
    post session_path, params: { email: "CAJERO@principal.test", password: SesionHelper::CLAVE }

    assert_redirected_to root_path
    follow_redirect!
    assert_response :success
    assert_select "#empresa-activa", "Pulpería La Principal"
  end

  test "login con varias membresías pasa por escoger empresa" do
    post session_path, params: { email: usuarios(:dueno).email, password: SesionHelper::CLAVE }

    assert_redirected_to seleccion_empresa_path
    follow_redirect!
    assert_select "#empresas li", 2
  end

  test "sin membresías y sin plataforma: página explicativa" do
    post session_path, params: { email: usuarios(:sin_membresia).email, password: SesionHelper::CLAVE }

    assert_redirected_to sin_acceso_path
    follow_redirect!
    assert_select "h1", "Todavía no tiene acceso"

    get root_path
    assert_redirected_to sin_acceso_path
  end

  test "usuario plataforma sin membresías va a la consola plataforma" do
    post session_path, params: { email: usuarios(:plataforma).email, password: SesionHelper::CLAVE }

    assert_redirected_to plataforma_root_path
    follow_redirect!
    assert_response :success
  end

  test "la consola plataforma es solo para usuarios plataforma" do
    iniciar_sesion(usuarios(:admin))
    get plataforma_root_path

    assert_response :forbidden
  end

  test "contraseña incorrecta o usuario desactivado no entran" do
    post session_path, params: { email: usuarios(:admin).email, password: "otra" }
    assert_redirected_to new_session_path
    assert_nil cookies[:session_id].presence

    post session_path, params: { email: usuarios(:desactivado).email, password: SesionHelper::CLAVE }
    assert_redirected_to new_session_path
    assert_nil cookies[:session_id].presence
  end

  test "cerrar sesión" do
    iniciar_sesion(usuarios(:admin))
    delete session_path

    assert_redirected_to new_session_path
    get root_path
    assert_redirected_to new_session_path
  end

  test "pide instrucciones para cambiar la contraseña" do
    assert_enqueued_email_with PasswordsMailer, :reset, args: [ usuarios(:admin) ] do
      post passwords_path, params: { email: usuarios(:admin).email }
    end
    assert_redirected_to new_session_path
  end

  test "cambia la contraseña con el token" do
    usuario = usuarios(:admin)
    put password_path(usuario.password_reset_token), params: { password: "nueva-clave", password_confirmation: "nueva-clave" }

    assert_redirected_to new_session_path
    assert usuario.reload.authenticate("nueva-clave")
  end
end
