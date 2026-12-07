require "test_helper"

# El escáner de compras, consumos, ajustes y traslados busca el código leído (JSON).
class Inventario::PorCodigoTest < ActionDispatch::IntegrationTest
  test "encuentra por código exacto, con el costo promedio para quien puede verlo" do
    iniciar_sesion(usuarios(:bodeguero))
    get por_codigo_inventario_productos_path(codigo: " 7421000000017 ")
    assert_response :success
    assert_equal({ "encontrado" => true, "id" => productos(:arroz).id, "codigo" => "7421000000017", "nombre" => "Arroz Progreso 1 lb",
                   "unidad" => "UND", "opcion" => "Arroz Progreso 1 lb · 7421000000017 (UND)", "costo" => "17.00" }, response.parsed_body)
  end

  test "sin distinguir mayúsculas si el exacto no existe (pistola con Bloq Mayús)" do
    iniciar_sesion(usuarios(:admin))
    get por_codigo_inventario_productos_path(codigo: "frijol-lb")
    assert_equal productos(:frijol).id, response.parsed_body["id"]
  end

  test "no encontrado: código desconocido, vacío, de otra empresa, un servicio o un producto inactivo" do
    iniciar_sesion(usuarios(:admin))
    con_tenant(empresas(:principal)) do
      Producto.create!(codigo: "SERV1", nombre: "Montaje y balanceo", precio_centavos: 15_000, servicio: true)
      Producto.create!(codigo: "VIEJO1", nombre: "Llanta descontinuada", precio_centavos: 100, activo: false)
    end
    [ "NO-EXISTE", "", productos(:clavos).codigo, "SERV1", "VIEJO1" ].each do |codigo|
      get por_codigo_inventario_productos_path(codigo: codigo)
      assert_equal({ "encontrado" => false }, response.parsed_body, codigo)
    end
    get por_codigo_inventario_productos_path(codigo: [ "7421000000017" ])
    assert_equal({ "encontrado" => false }, response.parsed_body)
  end

  test "el cajero lo consulta sin el costo; sin sesión no hay datos" do
    iniciar_sesion(usuarios(:cajero))
    get por_codigo_inventario_productos_path(codigo: "7421000000017")
    assert response.parsed_body["encontrado"]
    assert_nil response.parsed_body["costo"]

    delete session_path
    get por_codigo_inventario_productos_path(codigo: "7421000000017")
    assert_response :redirect
  end

  test "?codigo= llena el código del producto nuevo" do
    iniciar_sesion(usuarios(:bodeguero))
    get new_inventario_producto_path(codigo: "LL2055516MI")
    assert_select "#producto_codigo[value=?]", "LL2055516MI"
  end
end
