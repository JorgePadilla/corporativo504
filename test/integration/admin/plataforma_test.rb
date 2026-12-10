require "test_helper"

# Consola plataforma (/plataforma, solo usuario plataforma): empresas, tiendas, plan y módulos, primer admin.
class Admin::PlataformaTest < ActionDispatch::IntegrationTest
  include AdminCorreoHelper

  setup { iniciar_sesion(usuarios(:plataforma)) }

  test "lista todas las empresas con sus tiendas y admins (en /plataforma/empresas; /plataforma es el panel)" do
    get plataforma_empresas_path

    assert_response :success
    assert_select "#empresas-plataforma", /Pulpería La Principal/
    assert_select "#empresas-plataforma", /Ferretería La Segunda/
    assert_nil ActsAsTenant.current_tenant

    get plataforma_root_path
    assert_response :success
    assert_select "a[href='#{plataforma_empresas_path}']", text: "Empresas"
  end

  test "crea una empresa, su primera tienda con plan y módulos, y su primer admin que puede entrar" do
    post plataforma_empresas_path, params: { empresa: { razon_social: "Farmacia El Sol, S. de R.L.", nombre_comercial: "Farmacia El Sol",
                                                        rtn: "08011999000111", direccion: "Barrio Abajo", telefono: "2233-4455",
                                                        email: "sol@farmacia.hn" } }
    empresa = Empresa.find_by!(rtn: "08011999000111")
    assert_redirected_to plataforma_empresa_path(empresa)

    post plataforma_empresa_tiendas_path(empresa), params: { tienda: { nombre: "Sol Centro", establecimiento: "000", plan: "pro",
                                                                       modulos_activos: [ "", "inventario" ], crear_bodega: "1" } }
    assert_redirected_to plataforma_empresa_path(empresa)
    con_tenant(empresa) do
      tienda = Tienda.sole
      assert_equal [ "pro", { "inventario" => true, "reportes" => false, "demo" => false } ], [ tienda.plan, tienda.modulos ]
      assert tienda.modulo?(:inventario)
      refute tienda.modulo?(:reportes)
      assert_equal 1, tienda.bodegas.count
    end

    assert_enqueued_emails 1 do
      post plataforma_empresa_admins_path(empresa), params: { membresia: { email: "duena@farmacia.hn", nombre: "Dora Dueña" } }
    end
    assert_redirected_to plataforma_empresa_path(empresa)
    assert_match "Le enviamos a duena@farmacia.hn el enlace para crear su contraseña", flash[:notice]
    membresia = Usuario.find_by!(email: "duena@farmacia.hn").membresias.sole
    assert_equal [ empresa.id, "admin", nil ], membresia.values_at(:empresa_id, :rol, :tienda_id)

    follow_redirect!
    assert_select "#tiendas-plataforma", /Sol Centro/
    assert_select "#admins-plataforma", /Dora Dueña/

    cerrar_sesion
    crear_contrasena_desde_correo!("duena@farmacia.hn", "clave-segura-1")
    post session_path, params: { email: "duena@farmacia.hn", password: "clave-segura-1" }
    get admin_root_path
    assert_response :success
    assert_select "#empresa-activa", "Farmacia El Sol"
  end

  test "el primer admin con un correo existente no cambia su contraseña y el aviso lo dice" do
    digest = usuarios(:cajero).password_digest
    assert_enqueued_email_with InvitacionesMailer, :agregado, args: [ usuarios(:cajero), empresas(:secundaria), usuarios(:plataforma) ] do
      post plataforma_empresa_admins_path(empresas(:secundaria)), params: { membresia: { email: usuarios(:cajero).email, password: "otra-clave-9" } }
    end

    assert_redirected_to plataforma_empresa_path(empresas(:secundaria))
    assert_equal "#{usuarios(:cajero).nombre} ya tenía cuenta: es administrador de #{empresas(:secundaria).nombre_visible}. " \
                 "Entra con su contraseña de siempre; no se cambió. Le avisamos por correo.", flash[:notice]
    assert_equal digest, usuarios(:cajero).reload.password_digest
    assert usuarios(:cajero).membresias.exists?(empresa: empresas(:secundaria), rol: "admin")
  end

  test "cambia plan y módulos de una tienda y conserva otras llaves" do
    sin_tenant { tiendas(:norte).update!(modulos: { "inventario" => true, "otro" => true }) }

    patch plataforma_empresa_tienda_path(empresas(:principal), tiendas(:norte)),
          params: { tienda: { plan: "total", modulos_activos: [ "", "inventario", "reportes" ] } }
    assert_redirected_to plataforma_empresa_path(empresas(:principal))
    assert_equal [ "total", { "inventario" => true, "otro" => true, "reportes" => true, "demo" => false } ],
                 sin_tenant { tiendas(:norte).reload.values_at(:plan, :modulos) }

    patch plataforma_empresa_tienda_path(empresas(:principal), tiendas(:norte)), params: { tienda: { plan: "basico", modulos_activos: [ "" ] } }
    refute sin_tenant { tiendas(:norte).reload.modulo?(:inventario) }
  end

  test "una tienda solo se edita bajo su empresa (404 con otra empresa en la ruta)" do
    get edit_plataforma_empresa_tienda_path(empresas(:principal), tiendas(:segunda))
    assert_response :not_found
    patch plataforma_empresa_tienda_path(empresas(:principal), tiendas(:segunda)), params: { tienda: { plan: "total" } }
    assert_response :not_found
    assert_equal "basico", sin_tenant { tiendas(:segunda).reload.plan }
  end

  test "desactiva y activa una empresa; desactivada nadie entra" do
    patch estado_plataforma_empresa_path(empresas(:secundaria)), params: { activa: "0" }
    assert_redirected_to plataforma_empresa_path(empresas(:secundaria))
    refute empresas(:secundaria).reload.activa

    cerrar_sesion
    iniciar_sesion(usuarios(:cajero_segunda))
    get root_path
    assert_redirected_to sin_acceso_path
    cerrar_sesion

    iniciar_sesion(usuarios(:plataforma))
    patch estado_plataforma_empresa_path(empresas(:secundaria)), params: { activa: "1" }
    assert empresas(:secundaria).reload.activa
  end

  test "valida la empresa nueva" do
    assert_no_difference -> { Empresa.count } do
      post plataforma_empresas_path, params: { empresa: { razon_social: "", rtn: "123" } }
    end
    assert_response :unprocessable_content
    assert_select "#errores", /Razón social/

    post plataforma_empresas_path, params: { empresa: { razon_social: "Copia", rtn: empresas(:principal).rtn } }
    assert_response :unprocessable_content
  end
end
