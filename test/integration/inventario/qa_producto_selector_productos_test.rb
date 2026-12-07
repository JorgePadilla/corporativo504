require "test_helper"

# Compra, ajuste y traslado piden el producto con un <select> que trae TODO el catálogo (inventario_opciones_productos).
# Con los 5,000 productos de db/seeds/rendimiento.rb cada formulario pesa ~400 KB y el bodeguero busca el producto
# en una lista de 5,000 opciones, sin búsqueda ni escáner (la caja sí limita a PRODUCTOS_POR_PAGINA).
class QaProductoSelectorProductosTest < ActionDispatch::IntegrationTest
  setup do
    empresa = empresas(:principal)
    ahora = Time.current
    filas = Array.new(5_000) do |i|
      { empresa_id: empresa.id, codigo: format("REND-%05d", i + 1), nombre: "Producto de prueba #{i + 1}",
        categoria: "Rendimiento #{i % 20}", unidad: "UND", precio_centavos: 500 + i, costo_centavos: 300,
        tipo_isv: "g15", created_at: ahora, updated_at: ahora }
    end
    con_tenant(empresa) { filas.each_slice(1_000) { |lote| Producto.insert_all(lote) } }
  end

  test "los formularios de compra, ajuste y traslado no mandan el catálogo completo" do
    iniciar_sesion(usuarios(:bodeguero))
    { new_inventario_compra_path => "inventario_compra", new_inventario_ajuste_path => "inventario_ajuste",
      new_inventario_traslado_path => "inventario_traslado" }.each do |ruta, modelo|
      get ruta
      assert_response :success
      opciones = css_select("select##{modelo}_producto_id option, select##{modelo}_lineas_0_producto_id option").size
      assert_operator opciones, :<=, 200, "#{ruta}: el selector de producto trae #{opciones} opciones " \
                                           "(#{response.body.bytesize / 1024} KB de página)"
    end
  end

  test "buscar por nombre o escanear el código deja el producto a la mano" do
    iniciar_sesion(usuarios(:bodeguero))

    get new_inventario_compra_path(buscar: "Producto de prueba 4999")
    assert_response :success
    assert_select "select#inventario_compra_lineas_0_producto_id option", text: /Producto de prueba 4999 · REND-04999/
    assert_select "#aviso-catalogo", /5,00\d productos/

    get new_inventario_ajuste_path(buscar: "REND-03210") # el escáner manda el código exacto
    assert_select "select#inventario_ajuste_producto_id option[selected]", text: /REND-03210/

    arroz = productos(:arroz)
    get new_inventario_traslado_path(producto_id: arroz.id) # desde la fila del producto: siempre está en la lista
    assert_select "select#inventario_traslado_producto_id option[selected][value=?]", arroz.id.to_s
  end

  test "aislamiento: el buscador no encuentra productos de otra empresa" do
    iniciar_sesion(usuarios(:bodeguero))
    get new_inventario_compra_path(buscar: productos(:clavos).codigo)

    assert_select "select#inventario_compra_lineas_0_producto_id option[selected]", count: 0
    assert_respuesta_aislada(productos(:clavos).nombre)
  end
end
