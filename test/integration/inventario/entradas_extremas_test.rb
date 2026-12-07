require "test_helper"

# Entradas fuera de rango o mal formadas: se rechazan con 422/400, nunca un 500.
class Inventario::EntradasExtremasTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper
  include ComprasPruebasHelper

  setup do
    @centro = bodegas(:centro)
    @norte = bodegas(:norte)
    @arroz = productos(:arroz)
    iniciar_sesion(usuarios(:bodeguero))
  end

  test "una compra con cantidad enorme se rechaza con 422 y no toca el kardex" do
    assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      compra(cantidad: "99999999999999999", costo: "17")
    end
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Cantidad es demasiado grande \(máximo 999,999\.999\)/
  end

  test "un código de barras escaneado en la cantidad no se registra como compra" do
    %w[7421000000017 74210000].each do |codigo|
      compra(cantidad: codigo, costo: "17")
      assert_response :unprocessable_entity
      assert_select "#errores li", text: /Cantidad es demasiado grande/
    end
    assert_equal 0, existencia(@centro, @arroz)
  end

  test "la cantidad máxima sí se acepta" do
    compra(cantidad: "999,999.999", costo: "9,999,999.99", producto: productos(:frijol)) # LB: con decimales
    assert_response :redirect
    assert_equal 999_999_999, existencia(@centro, productos(:frijol))
  end

  test "una compra con costo enorme se rechaza con 422" do
    compra(cantidad: "1", costo: "999999999999999999")
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Costo unitario es demasiado grande \(máximo L 9,999,999\.99\)/

    compra(cantidad: "1", costo: "10,000,000")
    assert_response :unprocessable_entity
  end

  test "traslados y ajustes con cantidad enorme se rechazan con 422" do
    kardex!(@centro, @arroz, :compra, 10_000, costo_unit_centavos: 1_700)

    post inventario_traslados_path, params: { inventario_traslado: { bodega_origen_id: @centro.id, bodega_destino_id: @norte.id,
                                                                     producto_id: @arroz.id, cantidad: "99999999999999999" } }
    assert_response :unprocessable_entity
    post inventario_ajustes_path, params: { inventario_ajuste: { bodega_id: @centro.id, producto_id: @arroz.id, sentido: "sumar",
                                                                 cantidad: "99999999999999999", nota: "Conteo" } }
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Cantidad es demasiado grande/
    assert_equal 10_000, existencia(@centro, @arroz)
  end

  test "un producto con precio o stock mínimo enorme se rechaza con 422" do
    assert_no_difference -> { sin_tenant { Producto.count } } do
      post inventario_productos_path, params: { producto: { codigo: "BIG", nombre: "Big", unidad: "UND",
                                                            precio_lempiras: "999999999999999999", tipo_isv: "g15" } }
    end
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Precio es demasiado grande \(máximo L 9,999,999\.99\)/

    patch inventario_producto_path(@arroz), params: { producto: { stock_minimo: "99999999999999999" } }
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Stock mínimo es demasiado grande \(máximo 999,999\.999\)/
    assert_equal 10_000, @arroz.reload.stock_minimo_milesimas
  end

  test "un formulario enviado como texto responde 400, no revienta" do
    { inventario_compras_path => :inventario_compra, inventario_traslados_path => :inventario_traslado,
      inventario_ajustes_path => :inventario_ajuste }.each do |ruta, clave|
      post ruta, params: { clave => "x" }
      assert_response :bad_request, "#{ruta} con #{clave}=x"
      post ruta, params: { clave => [ "x" ] }
      assert_response :bad_request, "#{ruta} con #{clave}[]=x"
    end
  end

  test "una página enorme o mal escrita no revienta los listados" do
    kardex!(@centro, @arroz, :compra, 10_000, costo_unit_centavos: 1_700)
    [ inventario_productos_path(pagina: "99999999999999999999999"), inventario_existencias_path(pagina: "99999999999999999999999"),
      inventario_productos_path(pagina: [ "2" ]), inventario_existencias_path(pagina: "-5") ].each do |ruta|
      get ruta
      assert_response :success, ruta
      assert_select "#productos, #existencias", text: /Arroz/
    end
  end

  private
    def compra(cantidad:, costo:, producto: @arroz)
      post inventario_compras_path, params: parametros_compra(bodega: @centro, lineas: [ [ producto, cantidad, costo ] ], proveedor: "X")
    end
end
