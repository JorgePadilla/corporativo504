require "test_helper"

# Criterios de docs/PLAN.md (Multi-tenant y Roles): la empresa activa se verifica en cada request.
class EmpresaActivaTest < ActionDispatch::IntegrationTest
  def sesion_actual = SesionUsuario.order(:id).last

  test "llena Current y fija el tenant de la empresa activa" do
    iniciar_sesion(usuarios(:cajero))
    get root_path

    assert_response :success
    assert_select "#empresa-activa", empresas(:principal).nombre_visible
    assert_select "#usuario-actual", usuarios(:cajero).nombre
  end

  test "una membresía desactivada saca al usuario a escoger empresa (o a sin acceso)" do
    iniciar_sesion(usuarios(:cajero))
    get root_path
    assert_response :success

    membresias(:cajero).update!(activa: false)
    get root_path

    assert_redirected_to sin_acceso_path
    assert_nil sesion_actual.reload.empresa_id
  end

  test "membresía desactivada con otra empresa disponible: vuelve a escoger empresa" do
    iniciar_sesion(usuarios(:dueno), empresa: empresas(:secundaria))
    membresias(:dueno_segunda).update!(activa: false)

    get root_path
    assert_redirected_to seleccion_empresa_path
    assert_equal "Ya no tiene acceso a esa empresa.", flash[:alert]
  end

  test "una sesión que apunta a una empresa sin membresía se rechaza" do
    iniciar_sesion(usuarios(:cajero))
    sesion_actual.update!(empresa_id: empresas(:secundaria).id)

    get root_path
    assert_redirected_to seleccion_empresa_path
    assert_nil sesion_actual.reload.empresa_id

    follow_redirect! # su única empresa vigente queda escogida de nuevo
    assert_redirected_to root_path
    assert_equal empresas(:principal).id, sesion_actual.reload.empresa_id
  end

  test "no se puede escoger una empresa sin membresía" do
    iniciar_sesion(usuarios(:cajero))
    patch seleccion_empresa_path, params: { empresa_id: empresas(:secundaria).id }

    assert_redirected_to seleccion_empresa_path
    assert_equal empresas(:principal).id, sesion_actual.reload.empresa_id
  end

  test "un usuario desactivado vuelve al login en el siguiente request" do
    iniciar_sesion(usuarios(:admin))
    usuarios(:admin).update!(activo: false)

    get root_path
    assert_redirected_to new_session_path
  end

  test "una empresa desactivada deja de estar disponible" do
    iniciar_sesion(usuarios(:dueno), empresa: empresas(:secundaria))
    empresas(:secundaria).update!(activa: false)

    get root_path
    assert_redirected_to seleccion_empresa_path
  end

  test "el dueño solo ve la empresa activa y tiene el rol de esa membresía" do
    iniciar_sesion(usuarios(:dueno), empresa: empresas(:principal))
    get root_path
    assert_select "#empresa-activa", empresas(:principal).nombre_visible
    assert_select "#tiendas", /Tienda Centro/
    assert_select "#tiendas", /Tienda Norte/
    assert_respuesta_aislada(tiendas(:segunda).nombre, empresas(:secundaria).nombre_visible)
    assert_select "a[href=?]", admin_root_path      # admin en la principal
    get admin_root_path
    assert_response :success

    patch seleccion_empresa_path, params: { empresa_id: empresas(:secundaria).id }
    get root_path
    assert_select "#empresa-activa", empresas(:secundaria).nombre_visible
    assert_select "#tiendas", /Ferretería Guamilito/
    assert_respuesta_aislada(empresas(:principal).nombre_visible, tiendas(:centro).nombre, tiendas(:norte).nombre)
    assert_select "a[href=?]", admin_root_path, count: 0 # cajero en la segunda
    get admin_root_path
    assert_response :forbidden
    get pos_root_path
    assert_response :success
  end

  test "el panel del cajero y del bodeguero no promete cifras de ventas" do
    %i[cajero bodeguero].each do |usuario|
      iniciar_sesion(usuarios(usuario))
      get root_path

      assert_response :success
      assert_select "main", text: /ventas/i, count: 0
      cerrar_sesion
    end
  end

  test "una membresía limitada a una tienda solo ve esa tienda" do
    iniciar_sesion(usuarios(:cajero))
    get root_path

    assert_select "#tiendas", /Tienda Centro/
    assert_respuesta_aislada(tiendas(:norte).nombre)
  end

  test "el cajero no entra a reportes ni a administración" do
    iniciar_sesion(usuarios(:cajero))

    get reportes_root_path
    assert_response :forbidden
    get admin_root_path
    assert_response :forbidden
  end

  test "el tenant no queda fijado después del request" do
    iniciar_sesion(usuarios(:cajero))
    get root_path

    assert_nil ActsAsTenant.current_tenant
  end

  # QA (riesgo): una membresía limitada a una tienda desactivada seguía entrando.
  test "una membresía limitada a una tienda desactivada no da acceso a la empresa" do
    iniciar_sesion(usuarios(:cajero)) # cajero solo de la Tienda Centro
    get root_path
    assert_response :success

    sin_tenant { tiendas(:centro).update!(activa: false) }
    get root_path

    assert_redirected_to sin_acceso_path
    assert_equal "Ya no tiene acceso a esa empresa.", flash[:alert]
    assert_nil sesion_actual.reload.empresa_id
    assert_empty usuarios(:cajero).membresias_vigentes
  end

  test "con la tienda desactivada, el login no escoge esa empresa" do
    sin_tenant { tiendas(:centro).update!(activa: false) }
    iniciar_sesion(usuarios(:cajero))

    assert_redirected_to sin_acceso_path
    assert_nil sesion_actual.empresa_id
    get root_path
    assert_redirected_to sin_acceso_path
  end

  test "una membresía cuya tienda no aparece se niega en vez de abrirse a todas las tiendas" do
    iniciar_sesion(usuarios(:cajero))
    membresia = membresias(:cajero)
    # Apunta a una tienda de otra empresa (no la puede cargar con el tenant de la suya).
    membresia.update_column(:tienda_id, tiendas(:segunda).id)

    get root_path
    assert_redirected_to sin_acceso_path
    assert_nil sesion_actual.reload.empresa_id
  end

  test "con la tienda activa, la membresía limitada sigue entrando" do
    sin_tenant { tiendas(:norte).update!(activa: false) } # otra tienda de la misma empresa
    iniciar_sesion(usuarios(:cajero))
    get root_path

    assert_response :success
    assert_select "#tiendas", /Tienda Centro/
  end
end
