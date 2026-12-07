require "test_helper"

# Módulos por tienda (docs/DECISIONES.md: "los módulos se activan con tiendas.modulos").
# Venta, caja, facturación, catálogo y exportaciones al SAR van en todos los planes; inventario (existencias, bodegas,
# kardex, compras, ajustes y traslados) y reportes (cierres y diferencias) solo en las tiendas con el módulo.
class SeguridadModulosPorTiendaTest < ActionDispatch::IntegrationTest
  setup do
    membresias(:cajero_segunda).update!(rol: "admin")
    assert_not tiendas(:segunda).modulo?(:reportes)
    assert_not tiendas(:segunda).modulo?(:inventario)
    iniciar_sesion(usuarios(:cajero_segunda))
  end

  test "plan Básico sin módulo reportes no abre el cierre" do
    get reportes_cierre_path
    assert_response :forbidden
  end

  test "plan Básico sin módulo inventario no abre existencias" do
    get inventario_existencias_path
    assert_response :forbidden
  end

  test "plan Básico: catálogo y SAR sí; bodegas, kardex y movimientos no; el menú no ofrece lo que no tiene" do
    get inventario_productos_path
    assert_response :success
    get reportes_sar_root_path
    assert_response :success

    [ inventario_bodegas_path, new_inventario_compra_path, new_inventario_ajuste_path, new_inventario_traslado_path,
      reportes_diferencias_path ].each do |ruta|
      get ruta
      assert_response :forbidden, ruta
    end

    get root_path
    assert_response :success
    assert_select "nav a", text: "SAR"
    assert_select "nav a", text: "Reportes", count: 0
    assert_select "a", text: "Ver reportes", count: 0
  end

  test "plan Pro (inventario, sin reportes): inventario sí, cierre no" do
    cerrar_sesion
    membresias(:supervisor).update!(tienda: tiendas(:norte))
    iniciar_sesion(usuarios(:supervisor))

    get inventario_existencias_path
    assert_response :success
    get reportes_cierre_path
    assert_response :forbidden
  end

  test "plan Total: el admin de la empresa entra a reportes e inventario" do
    cerrar_sesion
    iniciar_sesion(usuarios(:admin))

    get reportes_cierre_path
    assert_response :success
    get inventario_existencias_path
    assert_response :success
  end

  test "las bodegas de una tienda sin el módulo inventario no salen en el inventario" do
    cerrar_sesion
    tiendas(:norte).update!(modulos: {})
    iniciar_sesion(usuarios(:admin))

    get inventario_bodegas_path
    assert_response :success
    assert_match bodegas(:centro).nombre, response.body
    assert_no_match bodegas(:norte).nombre, response.body
  end
end
