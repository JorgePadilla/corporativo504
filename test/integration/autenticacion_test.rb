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

  test "al cerrar sesión, un aviso pendiente no le aparece al siguiente usuario del navegador" do
    iniciar_sesion(usuarios(:dueno))
    patch seleccion_empresa_path, params: { empresa_id: empresas(:secundaria).id } # deja un aviso sin mostrar
    assert_predicate flash[:notice], :present?
    delete session_path
    follow_redirect!

    assert_no_match(/Trabajando en/, response.body, "el aviso del usuario anterior no debe verse en el login")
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

  # QA: con los campos vacíos decía "La contraseña se cambió." y cerraba las sesiones sin cambiar nada.
  test "cambiar la contraseña con campos vacíos o sin campos no cambia nada ni cierra sesiones" do
    usuario = usuarios(:admin)
    usuario.sesiones_usuario.create!(ip_address: "1.2.3.4", user_agent: "otro equipo")
    token = usuario.password_reset_token

    [ { password: "", password_confirmation: "" }, { password: "   ", password_confirmation: "   " }, {} ].each do |params|
      put password_path(token), params: params

      assert_response :unprocessable_entity
      assert_select "form[action=?]", password_path(token)
      assert_match "Escriba la contraseña nueva", flash[:alert]
      assert_nil flash[:notice]
      assert usuario.reload.authenticate(SesionHelper::CLAVE), "la contraseña no debía cambiar"
      assert_equal 1, usuario.sesiones_usuario.count, "no debía cerrar las sesiones"
    end
  end

  test "la contraseña nueva necesita 8 caracteres y la confirmación" do
    usuario = usuarios(:admin)
    usuario.sesiones_usuario.create!(ip_address: "1.2.3.4", user_agent: "otro equipo")
    token = usuario.password_reset_token

    put password_path(token), params: { password: "a", password_confirmation: "a" }
    assert_response :unprocessable_entity
    assert_match(/demasiado corto \(8 caracteres mínimo\)/, flash[:alert])

    put password_path(token), params: { password: "nueva-clave", password_confirmation: "otra-clave" }
    assert_response :unprocessable_entity
    assert_match(/no coincide/, flash[:alert])

    put password_path(token), params: { password: "nueva-clave" }
    assert_response :unprocessable_entity

    refute usuario.reload.authenticate("a")
    refute usuario.authenticate("nueva-clave")
    assert_equal 1, usuario.sesiones_usuario.count
  end
end
