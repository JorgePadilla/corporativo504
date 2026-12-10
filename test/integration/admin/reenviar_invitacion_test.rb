require "test_helper"

# Estado "Pendiente" y "Reenviar invitación" en la lista de usuarios del admin de la empresa y en la pestaña
# Usuarios de la consola plataforma (frente correo-invitaciones).
class Admin::ReenviarInvitacionTest < ActionDispatch::IntegrationTest
  RECIENTE = "Ya se envió hace un momento; espere unos minutos."

  # Cuenta pendiente con su membresía en la empresa. invitado_at queda en "ahora".
  def pendiente(email: "nora@principal.test", empresa: empresas(:principal))
    alta = Admin::AltaMembresia.new(empresa: empresa, email: email, nombre: "Nora Nueva", rol: "cajero")
    assert alta.guardar, alta.errors.full_messages.to_sentence
    clear_enqueued_jobs
    alta.membresia
  end

  def fila(tabla, nombre) = css_select("#{tabla} tbody tr").find { |tr| tr.text.include?(nombre) }

  test "el admin ve Pendiente y reenvía la invitación; respeta los 5 minutos" do
    membresia = pendiente
    iniciar_sesion(usuarios(:admin))

    get admin_membresias_path
    assert_match(/Pendiente/, fila("#membresias", "Nora Nueva").text)
    assert_match(/Reenviar invitación/, fila("#membresias", "Nora Nueva").text)
    assert_no_match(/Pendiente|Reenviar invitación/, fila("#membresias", "María Cajera").text)

    # Recién invitada: no reenvía.
    assert_no_enqueued_emails { post reenviar_invitacion_admin_membresia_path(membresia) }
    assert_redirected_to admin_membresias_path
    assert_equal RECIENTE, flash[:alert]

    travel 6.minutes do
      assert_enqueued_email_with InvitacionesMailer, :bienvenida, args: [ membresia.usuario, empresas(:principal), usuarios(:admin) ] do
        post reenviar_invitacion_admin_membresia_path(membresia)
      end
      assert_redirected_to admin_membresias_path
      assert_match "Le reenviamos a nora@principal.test la invitación", flash[:notice]
      assert_match "vence en 72 horas", flash[:notice]
      assert_in_delta Time.current, membresia.usuario.reload.invitado_at, 1.second

      # Segundo clic: no manda otro correo.
      assert_no_enqueued_emails { post reenviar_invitacion_admin_membresia_path(membresia) }
      assert_equal RECIENTE, flash[:alert]
    end
  end

  test "solo a pendientes: quien ya creó su contraseña no recibe otra invitación" do
    iniciar_sesion(usuarios(:admin))

    assert_no_enqueued_emails { post reenviar_invitacion_admin_membresia_path(membresias(:cajero)) }
    assert_redirected_to admin_membresias_path
    assert_match "ya creó su contraseña", flash[:alert]
  end

  test "una membresía o un usuario desactivado no recibe la invitación" do
    membresia = pendiente
    membresia.update!(activa: false)
    iniciar_sesion(usuarios(:admin))

    get admin_membresias_path
    assert_no_match(/Pendiente|Reenviar invitación/, fila("#membresias", "Nora Nueva").text)
    travel 6.minutes do
      assert_no_enqueued_emails { post reenviar_invitacion_admin_membresia_path(membresia) }
      assert_match "desactivado", flash[:alert]
    end
  end

  test "un cajero o un supervisor recibe 403 al reenviar" do
    membresia = pendiente
    %i[cajero supervisor].each do |rol|
      iniciar_sesion(usuarios(rol))
      travel 6.minutes do
        assert_no_enqueued_emails { post reenviar_invitacion_admin_membresia_path(membresia) }
      end
      assert_response :forbidden
      cerrar_sesion
    end
  end

  test "aislamiento: el admin de otra empresa no reenvía a una membresía ajena (404)" do
    ajena = pendiente(email: "ajena@segunda.test", empresa: empresas(:secundaria))
    iniciar_sesion(usuarios(:admin))

    travel 6.minutes do
      assert_no_enqueued_emails { post reenviar_invitacion_admin_membresia_path(ajena) }
    end
    assert_response :not_found
  end

  test "plataforma: ve Pendiente en Usuarios y en Resumen, y reenvía con el límite de 5 minutos" do
    membresia = pendiente
    iniciar_sesion(usuarios(:plataforma))

    get plataforma_empresa_usuarios_path(empresas(:principal))
    assert_match(/Pendiente/, fila("#usuarios-plataforma", "Nora Nueva").text)
    assert_match(/Reenviar invitación/, fila("#usuarios-plataforma", "Nora Nueva").text)
    assert_no_match(/Pendiente|Reenviar invitación/, fila("#usuarios-plataforma", "Ana Admin").text)

    assert_no_enqueued_emails { post reenviar_invitacion_plataforma_empresa_usuario_path(empresas(:principal), membresia) }
    assert_equal RECIENTE, flash[:alert]

    travel 6.minutes do
      assert_enqueued_email_with InvitacionesMailer, :bienvenida, args: [ membresia.usuario, empresas(:principal), usuarios(:plataforma) ] do
        post reenviar_invitacion_plataforma_empresa_usuario_path(empresas(:principal), membresia)
      end
      assert_redirected_to plataforma_empresa_usuarios_path(empresas(:principal))
      assert_match "Le reenviamos", flash[:notice]
    end
  end

  test "plataforma: el primer admin pendiente se ve como Pendiente en el Resumen de la empresa" do
    alta = Admin::AltaMembresia.new(empresa: empresas(:secundaria), email: "duena@segunda.test", nombre: "Dora Dueña", rol: "admin")
    assert alta.guardar, alta.errors.full_messages.to_sentence
    iniciar_sesion(usuarios(:plataforma))

    get plataforma_empresa_path(empresas(:secundaria))
    assert_match(/Pendiente/, fila("#admins-plataforma", "Dora Dueña").text)
  end

  test "plataforma: con otra empresa en la ruta, 404; un rol de empresa recibe 403" do
    membresia = pendiente
    iniciar_sesion(usuarios(:plataforma))
    travel 6.minutes do
      assert_no_enqueued_emails { post reenviar_invitacion_plataforma_empresa_usuario_path(empresas(:secundaria), membresia) }
    end
    assert_response :not_found
    cerrar_sesion

    iniciar_sesion(usuarios(:admin))
    travel 6.minutes do
      assert_no_enqueued_emails { post reenviar_invitacion_plataforma_empresa_usuario_path(empresas(:principal), membresia) }
    end
    assert_response :forbidden
  end
end
