require "test_helper"

# Frente ui: login, escoger empresa, sin acceso, acceso denegado y páginas de error con el tema Vidrio Claro.
class PantallasUiTest < ActionDispatch::IntegrationTest
  test "el login trae marca, ilustración, campos y el botón Entrar" do
    get new_session_path

    assert_response :success
    assert_select "html[lang=es]"
    assert_select "#marca-sesion img[data-ilustracion='store-discount-open'][alt='']"
    assert_select "form#login input[type=email][name=email][autocomplete=username]"
    assert_select "form#login [data-controller='ui--clave'] input[type=password][name=password][data-ui--clave-target=campo]"
    assert_select "form#login button[aria-label='Mostrar contraseña'][aria-pressed=false]"
    assert_select "form#login button[type=submit]", /Entrar/
    assert_select "a[href=?]", new_password_path, "¿Olvidó su contraseña?"
    assert_select ".tarjeta-vidrio.animate-entra"
  end

  ENFOCABLES = "a[href], input:not([type=hidden]), button, select, textarea".freeze

  test "login con teclado: Tab va del correo a la contraseña y '¿Olvidó su contraseña?' queda después de Entrar" do
    get new_session_path

    orden = Nokogiri::HTML5(response.body).css(ENFOCABLES).reject { |e| e["tabindex"] == "-1" }
    nombres = orden.map { |e| e["name"] || e["type"] || e.text.strip }
    i_correo = nombres.index("email")
    siguiente = orden[i_correo + 1]

    assert_equal "password", siguiente["name"],
                 "Tab desde el correo cae en #{siguiente.name} #{siguiente.text.strip.inspect}, no en la contraseña"
    i_entrar = orden.index { |e| e["type"] == "submit" }
    i_olvido = orden.index { |e| e["href"] == new_password_path }
    assert_operator i_olvido, :>, i_entrar, "el enlace de recuperar va después del botón Entrar"
  end

  test "el login rechazado muestra el aviso con sacudida" do
    post session_path, params: { email: usuarios(:admin).email, password: "otra" }
    follow_redirect!

    assert_select "#alert.animate-sacude[role=alert]", /Correo o contraseña incorrectos/
  end

  test "recuperar y cambiar la contraseña usan el mismo tema" do
    get new_password_path
    assert_select "h1", "¿Olvidó su contraseña?"
    assert_select ".tarjeta-vidrio form input[type=email]"

    get edit_password_path(usuarios(:admin).password_reset_token)
    assert_select "h1", "Nueva contraseña"
    assert_select "[data-controller='ui--clave'] input[name=password]"
    assert_select "input[name=password_confirmation]"
  end

  test "escoger empresa: una tarjeta por membresía, con la activa marcada" do
    iniciar_sesion(usuarios(:dueno), empresa: empresas(:secundaria))
    get seleccion_empresa_path

    assert_select "#empresas li", 2
    assert_select "#empresas li.animate-entra", 2
    assert_select "#empresas button.tarjeta-viva", 2
    assert_select "#empresas button.border-primario", text: /Ferretería La Segunda/
    assert_select "#empresas button", text: /Activa/, count: 1
  end

  test "sin acceso usa la ilustración del candado" do
    iniciar_sesion(usuarios(:sin_membresia))
    get sin_acceso_path

    assert_select "h1", "Todavía no tiene acceso"
    assert_select "img[data-ilustracion='password-lock-key']"
  end

  test "acceso denegado (403) usa la ilustración del candado" do
    iniciar_sesion(usuarios(:admin))
    get plataforma_root_path

    assert_response :forbidden
    assert_select "[role=status] h2", "Acceso denegado"
    assert_select "[role=status] img[data-ilustracion='password-lock-key']"
  end

  test "el layout conserva menú, ids y la marca, y no muestra la otra empresa" do
    iniciar_sesion(usuarios(:admin))
    get root_path

    assert_select "nav[aria-label=Principal] .marca-504"
    assert_select "#empresa-activa", empresas(:principal).nombre_visible
    assert_select "#usuario-actual", usuarios(:admin).nombre
    assert_select "nav form button", "Salir"
    assert_respuesta_aislada(empresas(:secundaria).nombre_visible, empresas(:secundaria).razon_social)
  end
end
