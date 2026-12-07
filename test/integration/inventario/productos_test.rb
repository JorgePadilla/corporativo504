require "test_helper"

class Inventario::ProductosTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper

  setup { iniciar_sesion(usuarios(:bodeguero)) }

  def producto_nuevo(**cambios)
    { codigo: "7421000000999", nombre: "Café molido 400 g", categoria: "Abarrotes", unidad: "UND",
      precio_lempiras: "115.50", tipo_isv: "g15", stock_minimo: "12" }.merge(cambios)
  end

  test "crea un producto con precio en centavos y stock mínimo en milésimas" do
    assert_difference -> { sin_tenant { Producto.count } } do
      post inventario_productos_path, params: { producto: producto_nuevo(costo_centavos: 99_999) }
    end
    producto = sin_tenant { Producto.find_by!(codigo: "7421000000999") }
    assert_redirected_to inventario_productos_path(q: producto.codigo)
    assert_equal [ empresas(:principal).id, 11_550, 12_000, 0, "g15", "UND" ],
                 [ producto.empresa_id, producto.precio_centavos, producto.stock_minimo_milesimas, producto.costo_centavos,
                   producto.tipo_isv, producto.unidad ]

    follow_redirect!
    assert_select "#productos", text: /Café molido 400 g/
    assert_select "#productos", text: /L 115\.50/
  end

  test "sin código recibe uno interno de solo letras y números (P000001, P000002…)" do
    post inventario_productos_path, params: { producto: producto_nuevo(codigo: "") }
    post inventario_productos_path, params: { producto: producto_nuevo(codigo: " ", nombre: "Café molido 200 g") }
    codigos = sin_tenant { Producto.where(empresa: empresas(:principal), nombre: [ "Café molido 400 g", "Café molido 200 g" ]).order(:id).pluck(:codigo) }
    assert_equal %w[P000001 P000002], codigos

    sin_tenant { Producto.create!(empresa: empresas(:principal), codigo: "P000041", nombre: "Otro", precio_centavos: 100) }
    post inventario_productos_path, params: { producto: producto_nuevo(codigo: "", nombre: "Café de palo") }
    assert_equal "P000042", sin_tenant { Producto.find_by!(nombre: "Café de palo").codigo }
  end

  test "acepta precios con L y comas de miles; libras con decimales" do
    post inventario_productos_path, params: { producto: producto_nuevo(precio_lempiras: "L 1,250.5", unidad: "LB",
                                                                       stock_minimo: "2.5", tipo_isv: "exento") }
    producto = sin_tenant { Producto.find_by!(codigo: "7421000000999") }
    assert_equal [ 125_050, 2_500, "LB", "exento" ], [ producto.precio_centavos, producto.stock_minimo_milesimas, producto.unidad, producto.tipo_isv ]
  end

  test "rechaza código repetido, precio mal escrito, unidad desconocida y stock mínimo negativo" do
    assert_no_difference -> { sin_tenant { Producto.count } } do
      post inventario_productos_path, params: { producto: producto_nuevo(codigo: productos(:arroz).codigo, precio_lempiras: "12,5",
                                                                         unidad: "KG", stock_minimo: "-1") }
    end
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Código ya está en uso/
    assert_select "#errores li", text: /Precio no es un monto válido/
    assert_select "#errores li", text: /Unidad no está incluido en la lista/
    assert_select "#errores li", text: /Stock mínimo debe ser mayor o igual que 0/
    assert_select "input[name='producto[precio_lempiras]'][value='12,5']"
  end

  test "el mismo código se puede usar en otra empresa" do
    post inventario_productos_path, params: { producto: producto_nuevo(codigo: productos(:clavos).codigo) }
    assert_response :redirect
  end

  test "edita precio, ISV y desactiva; el costo no se toca desde el formulario" do
    arroz = productos(:arroz)
    get edit_inventario_producto_path(arroz)
    assert_select "input[name='producto[precio_lempiras]'][value='21.50']"
    assert_select "input[name='producto[stock_minimo]'][value='10']"
    assert_select "#costo-promedio", "L 17.00"

    patch inventario_producto_path(arroz), params: { producto: { precio_lempiras: "22", tipo_isv: "g18", activo: "0",
                                                                 costo_centavos: 1 } }
    arroz.reload
    assert_equal [ 2_200, "g18", false, 1_700 ], [ arroz.precio_centavos, arroz.tipo_isv, arroz.activo, arroz.costo_centavos ]

    get inventario_productos_path
    assert_select "#productos", text: /Arroz Progreso/, count: 0
    get inventario_productos_path(estado: "inactivos")
    assert_select "#productos", text: /Arroz Progreso/
  end

  test "busca por código o nombre y filtra por categoría e impuesto" do
    get inventario_productos_path(q: "frijol")
    assert_select "#productos tbody tr", 1
    assert_select "#productos", text: /Frijol rojo/

    get inventario_productos_path(q: "7421000000024")
    assert_select "#productos", text: /Cerveza Salva Vida/

    get inventario_productos_path(categoria: "Granos")
    assert_select "#productos tbody tr", 2

    get inventario_productos_path(isv: "g18")
    assert_select "#productos tbody tr", 1
    assert_select "#productos", text: /Cerveza/

    get inventario_productos_path(q: "%")
    assert_select "#productos", text: /No hay productos con ese filtro/
  end

  test "pagina de 50 en 50" do
    con_tenant(empresas(:principal)) do
      filas = (1..60).map do |i|
        { codigo: format("PAG-%03d", i), nombre: format("Producto paginado %03d", i), unidad: "UND", precio_centavos: 100,
          tipo_isv: "g15", empresa_id: empresas(:principal).id }
      end
      Producto.insert_all!(filas)
    end

    get inventario_productos_path(q: "paginado")
    assert_select "#productos tbody tr", 50
    assert_select "nav[aria-label='Paginación']", text: /Mostrando 50 de 60/
    assert_select "a[rel=next]"

    get inventario_productos_path(q: "paginado", pagina: 2)
    assert_select "#productos tbody tr", 10
    assert_select "#productos", text: /Producto paginado 060/
  end

  test "existencias y valor del inventario en el catálogo" do
    kardex!(bodegas(:centro), productos(:arroz), :compra, 4_000, costo_unit_centavos: 1_750)
    kardex!(bodegas(:norte), productos(:arroz), :compra, 2_000, costo_unit_centavos: 1_750)

    get inventario_productos_path(q: "Arroz")
    assert_select "#productos td", text: "6 UND"
    assert_select "#productos", text: /Bajo mínimo/ # mínimo 10
    # 6 × L 17.50 = L 105.00
    assert_select "#valor-inventario", text: /L 105\.00/
  end

  test "la búsqueda trata % y _ como letras, no como comodines" do
    post inventario_productos_path, params: { producto: producto_nuevo(codigo: "A_1", nombre: "Alcohol 70%", stock_minimo: "0") }
    post inventario_productos_path, params: { producto: producto_nuevo(codigo: "AB1", nombre: "Alcohol 700 ml", stock_minimo: "0") }

    get inventario_productos_path(q: "70%")
    assert_select "#productos", text: /Alcohol 70%/
    assert_select "#productos", text: /Alcohol 700 ml/, count: 0

    get inventario_productos_path(q: "A_1")
    assert_select "#productos", text: /Alcohol 70%/
    assert_select "#productos", text: /Alcohol 700 ml/, count: 0

    get inventario_existencias_path(q: "70%")
    assert_select "#existencias", text: /Alcohol 70%/
    assert_select "#existencias", text: /Alcohol 700 ml/, count: 0
  end
end
