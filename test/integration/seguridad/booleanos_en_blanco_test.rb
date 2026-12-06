require "test_helper"

class SeguridadBooleanosEnBlancoTest < ActionDispatch::IntegrationTest
  test "admin: activa/activo en blanco no da 500" do
    iniciar_sesion(usuarios(:admin))
    patch admin_tienda_path(tiendas(:centro)), params: { tienda: { activa: "" } }
    assert_includes [ 302, 422 ], response.status
    patch admin_caja_path(cajas(:caja1)), params: { caja: { activa: "" } }
    assert_includes [ 302, 422 ], response.status
    patch inventario_producto_path(productos(:arroz)), params: { producto: { activo: "" } }
    assert_includes [ 302, 422 ], response.status
    post inventario_bodegas_path, params: { bodega: { nombre: "Nueva", tienda_id: tiendas(:centro).id, activa: "" } }
    assert_includes [ 302, 422 ], response.status
  end

  test "plataforma: tienda con activa en blanco no da 500" do
    iniciar_sesion(usuarios(:plataforma))
    patch plataforma_empresa_tienda_path(empresas(:principal), tiendas(:centro)), params: { tienda: { activa: "" } }
    assert_includes [ 302, 422 ], response.status
  end
end
