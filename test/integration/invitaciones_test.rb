require "test_helper"

# Crear la contraseña con el enlace de la invitación (frente correo-invitaciones): 72 horas, un solo uso, entra
# directo y "Pendiente" desaparece.
class InvitacionesTest < ActionDispatch::IntegrationTest
  VENCIDO = "El enlace de invitación venció o ya se usó. Pida uno nuevo con «¿Olvidó su contraseña?» o a su administrador."

  # Cuenta nueva dada de alta por el admin de la empresa principal (queda Pendiente, sin contraseña conocida).
  def invitar(email: "nora@principal.test", empresa: empresas(:principal))
    alta = Admin::AltaMembresia.new(empresa: empresa, email: email, nombre: "Nora Nueva", rol: "cajero", invitado_por: usuarios(:admin))
    assert alta.guardar, alta.errors.full_messages.to_sentence
    alta.usuario
  end

  def crear(token, clave = "clave-de-nora-1", confirmacion = clave)
    patch invitacion_path(token), params: { password: clave, password_confirmation: confirmacion }
  end

  test "muestra la bienvenida con sus empresas y pide contraseña y confirmación" do
    usuario = invitar
    get edit_invitacion_path(usuario.generate_token_for(:invitacion))

    assert_response :success
    assert_select "h1", "Bienvenido, Nora Nueva"
    assert_select "#empresas-invitacion", /#{empresas(:principal).nombre_visible}/
    assert_select "#form-invitacion input[type=password]", 2
    assert_respuesta_aislada(empresas(:secundaria).nombre_visible)
  end

  test "al crear la contraseña entra directo, el enlace deja de servir y Pendiente desaparece" do
    usuario = invitar
    token = usuario.generate_token_for(:invitacion)

    crear(token)
    assert_redirected_to root_url # una sola empresa: queda escogida, como en el login
    assert cookies[:session_id].present?
    follow_redirect!
    assert_response :success
    assert_select "#empresa-activa", empresas(:principal).nombre_visible
    usuario.reload
    refute usuario.pendiente_de_invitacion?
    assert usuario.authenticate("clave-de-nora-1")

    cerrar_sesion
    get edit_invitacion_path(token)
    assert_redirected_to new_password_path
    assert_equal VENCIDO, flash[:alert]
    crear(token, "otra-clave-123")
    assert_redirected_to new_password_path
    refute usuario.reload.authenticate("otra-clave-123")

    iniciar_sesion(usuarios(:admin))
    get admin_membresias_path
    fila = css_select("#membresias tbody tr").find { |tr| tr.text.include?("Nora Nueva") }
    assert_no_match(/Pendiente/, fila.text)
    assert_no_match(/Reenviar invitación/, fila.text)
  end

  test "con varias empresas, al crear la contraseña va a escoger la empresa" do
    usuario = invitar
    Membresia.create!(usuario: usuario, empresa: empresas(:secundaria), rol: "cajero")

    crear(usuario.generate_token_for(:invitacion))
    assert_redirected_to seleccion_empresa_path
  end

  test "el enlace sirve a las 71 horas y no a las 73" do
    usuario = invitar
    token = usuario.generate_token_for(:invitacion)

    travel 71.hours do
      get edit_invitacion_path(token)
      assert_response :success
    end
    travel 73.hours do
      get edit_invitacion_path(token)
      assert_redirected_to new_password_path
      assert_equal VENCIDO, flash[:alert]
      crear(token)
      assert_redirected_to new_password_path
      assert usuario.reload.pendiente_de_invitacion?
    end
  end

  test "un enlace alterado o el token de otro propósito no sirven" do
    usuario = invitar
    [ "no-es-un-token", usuario.password_reset_token ].each do |token|
      get edit_invitacion_path(token)
      assert_redirected_to new_password_path
      assert_equal VENCIDO, flash[:alert]
    end
  end

  test "un usuario desactivado no puede usar la invitación" do
    usuario = invitar
    token = usuario.generate_token_for(:invitacion)
    usuario.update!(activo: false)

    get edit_invitacion_path(token)
    assert_redirected_to new_password_path
    crear(token)
    assert_redirected_to new_password_path
    assert usuario.reload.pendiente_de_invitacion?
    assert_nil cookies[:session_id].presence
  end

  test "las validaciones de la contraseña son las mismas que al cambiarla" do
    usuario = invitar
    token = usuario.generate_token_for(:invitacion)

    crear(token, "")
    assert_response :unprocessable_entity
    assert_match "Escriba la contraseña nueva", flash[:alert]
    crear(token, "clave\u0000nueva1")
    assert_response :unprocessable_entity
    assert_match "caracteres de control", flash[:alert]
    patch invitacion_path(token), params: { password: "clave-de-nora-1" }
    assert_response :unprocessable_entity
    crear(token, "corta")
    assert_response :unprocessable_entity
    assert_select "h1", "Bienvenido, Nora Nueva"
    assert_select "form[action=?]", invitacion_path(token)

    assert usuario.reload.pendiente_de_invitacion?
    assert_nil cookies[:session_id].presence
  end

  test "un pendiente que usa «¿Olvidó su contraseña?» también entra y queda marcado; la invitación deja de servir" do
    usuario = invitar
    invitacion = usuario.generate_token_for(:invitacion)

    assert_enqueued_email_with PasswordsMailer, :reset, args: [ usuario ] do
      post passwords_path, params: { email: usuario.email }
    end
    put password_path(usuario.password_reset_token), params: { password: "clave-de-nora-1", password_confirmation: "clave-de-nora-1" }
    assert_redirected_to new_session_path
    refute usuario.reload.pendiente_de_invitacion?

    get edit_invitacion_path(invitacion)
    assert_redirected_to new_password_path
  end

  test "una cuenta pendiente que agregan a otra empresa recibe la invitación otra vez, no el aviso" do
    usuario = invitar
    alta = Admin::AltaMembresia.new(empresa: empresas(:secundaria), email: usuario.email, rol: "cajero", invitado_por: usuarios(:dueno))

    travel 10.minutes do
      assert_enqueued_email_with InvitacionesMailer, :bienvenida, args: [ usuario, empresas(:secundaria), usuarios(:dueno) ] do
        assert alta.guardar, alta.errors.full_messages.to_sentence
      end
      assert alta.invitacion_enviada?
      assert_in_delta Time.current, usuario.reload.invitado_at, 1.second
      assert_match "todavía no crea su contraseña", alta.aviso("se agregó a la empresa")
      assert_match "vence en 72 horas", alta.aviso("se agregó a la empresa")
    end
  end
end
