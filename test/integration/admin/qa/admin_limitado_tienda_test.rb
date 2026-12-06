require "test_helper"

# Hallazgo de QA: un admin limitado a una tienda podía desactivar su propia tienda y quedaba fuera del sistema
# junto con todo el personal de esa tienda. Activar o desactivar una tienda es para un admin de toda la empresa.
class Admin::QaAdminLimitadoTiendaTest < ActionDispatch::IntegrationTest
  setup do
    @limitado = Usuario.create!(nombre: "Admin Centro", email: "admin.centro@principal.test", password: SesionHelper::CLAVE)
    Membresia.create!(usuario: @limitado, empresa: empresas(:principal), rol: "admin", tienda: tiendas(:centro))
  end

  test "un admin limitado no se deja fuera desactivando su propia tienda" do
    iniciar_sesion(@limitado)

    patch admin_tienda_path(tiendas(:centro)), params: { tienda: { activa: "0" } }
    get admin_root_path
    assert_response :success, "tras desactivar su tienda el admin limitado fue enviado a #{response.location}"
    assert sin_tenant { tiendas(:centro).reload.activa }
  end

  test "el admin limitado edita su tienda sin la casilla de activa" do
    iniciar_sesion(@limitado)

    get edit_admin_tienda_path(tiendas(:centro))
    assert_response :success
    assert_select "input[name='tienda[activa]']", count: 0

    patch admin_tienda_path(tiendas(:centro)), params: { tienda: { nombre: "Centro renovado", activa: "0" } }
    assert_redirected_to admin_tiendas_path
    tienda = sin_tenant { tiendas(:centro).reload }
    assert_equal [ "Centro renovado", true ], [ tienda.nombre, tienda.activa ]
  end

  test "un admin de toda la empresa sí desactiva una tienda" do
    iniciar_sesion(usuarios(:admin))

    get edit_admin_tienda_path(tiendas(:norte))
    assert_select "input[name='tienda[activa]']"

    patch admin_tienda_path(tiendas(:norte)), params: { tienda: { activa: "0" } }
    assert_redirected_to admin_tiendas_path
    refute sin_tenant { tiendas(:norte).reload.activa }
  end
end
