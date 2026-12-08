require "test_helper"

# Llantera (cliente 2): medida y condición en el formulario de productos, en los filtros y en las búsquedas de
# productos, existencias y la caja. Los nombres de prueba no llevan la medida: se encuentran solo por productos.medida.
class Inventario::LlantasTest < ActionDispatch::IntegrationTest
  setup do
    con_tenant(empresas(:principal)) do
      @michelin = Producto.create!(codigo: "LLMIPRI", nombre: "Llanta Michelin Primacy", unidad: "UND", precio_centavos: 285_000,
                                   tipo_isv: "g15", medida: "205/55r16", condicion: "nueva")
      @hankook = Producto.create!(codigo: "LLHKVEN", nombre: "Llanta Hankook Ventus", unidad: "UND", precio_centavos: 239_000,
                                  tipo_isv: "g15", medida: "205/55R16")
      @usada = Producto.create!(codigo: "LUFS01", nombre: "Llanta Firestone revisada", unidad: "UND", precio_centavos: 95_000,
                                tipo_isv: "g15", medida: "215/60R16", condicion: "usada")
    end
    @ajena = con_tenant(empresas(:secundaria)) do
      Producto.create!(codigo: "LLAJENA", nombre: "Llanta de la otra empresa", unidad: "UND", precio_centavos: 100_000,
                       tipo_isv: "g15", medida: "205/55R16", condicion: "nueva")
    end
  end

  def codigos_en_tabla(id) = css_select("##{id} tbody tr").map { |fila| fila.css("td").first.text.strip }

  test "el formulario guarda la medida en mayúsculas y la condición; «—» la deja vacía" do
    iniciar_sesion(usuarios(:admin))
    get new_inventario_producto_path
    assert_select "input#producto_medida[placeholder=?]", "205/55R16"
    assert_select "select#producto_condicion option", 3
    assert_select "select#producto_condicion option[value='']", "—"

    post inventario_productos_path, params: { producto: { codigo: "LL1856515BS", nombre: "Llanta Bridgestone Ecopia", unidad: "UND",
                                                          precio_lempiras: "2150", tipo_isv: "g15", medida: " 185/65r15 ",
                                                          condicion: "usada" } }
    producto = con_tenant(empresas(:principal)) { Producto.find_by!(codigo: "LL1856515BS") }
    assert_equal [ "185/65R15", "usada" ], [ producto.medida, producto.condicion ]

    patch inventario_producto_path(producto), params: { producto: { medida: "", condicion: "" } }
    assert_redirected_to inventario_productos_path(q: producto.codigo)
    producto.reload
    assert_nil producto.medida
    assert_nil producto.condicion

    patch inventario_producto_path(producto), params: { producto: { condicion: "reencauchada" } }
    assert_response :unprocessable_entity
    assert_nil producto.reload.condicion
  end

  test "productos: buscar «205/55» encuentra todas las marcas; filtros por medida y condición" do
    iniciar_sesion(usuarios(:admin))
    get inventario_productos_path(q: "205/55")
    assert_equal %w[LLHKVEN LLMIPRI], codigos_en_tabla("productos").sort
    assert_select "#productos th", text: "Medida"
    assert_select "#productos td", text: /215\/60R16\s*Usada/, count: 0

    get inventario_productos_path(medida: "r16")
    assert_equal %w[LLHKVEN LLMIPRI LUFS01], codigos_en_tabla("productos").sort
    get inventario_productos_path(medida: "215")
    assert_equal %w[LUFS01], codigos_en_tabla("productos")
    assert_select "#productos td", text: /215\/60R16\s*Usada/
    get inventario_productos_path(condicion: "usada")
    assert_equal %w[LUFS01], codigos_en_tabla("productos")
    get inventario_productos_path(condicion: "nueva", medida: "205")
    assert_equal %w[LLMIPRI], codigos_en_tabla("productos")
    get inventario_productos_path(condicion: "reencauchada", q: "Llanta")
    assert_equal 3, codigos_en_tabla("productos").size # una condición desconocida no filtra
    assert_respuesta_aislada(@ajena.codigo, @ajena.nombre)
  end

  test "sin medidas en el catálogo no se muestran la columna ni los filtros" do
    con_tenant(empresas(:principal)) { Producto.where.not(medida: nil).update_all(medida: nil, condicion: nil) }
    iniciar_sesion(usuarios(:admin))
    get inventario_productos_path
    assert_select "#productos th", text: "Medida", count: 0
    assert_select "#filtros input[name=medida]", 0
    get inventario_existencias_path
    assert_select "#existencias th", text: "Medida", count: 0
  end

  test "existencias: búsqueda y filtros por medida y condición, sin productos de otra empresa" do
    iniciar_sesion(usuarios(:bodeguero))
    get inventario_existencias_path(q: "205/55")
    assert_response :success
    assert_equal %w[LLHKVEN LLMIPRI], codigos_en_tabla("existencias").sort
    assert_select "#existencias th", text: "Medida"
    assert_select "#filtros input[name=medida]"
    assert_select "#filtros select[name=condicion]"

    get inventario_existencias_path(medida: "215/60")
    assert_equal %w[LUFS01], codigos_en_tabla("existencias")
    get inventario_existencias_path(condicion: "usada")
    assert_equal %w[LUFS01], codigos_en_tabla("existencias")
    get inventario_existencias_path(medida: "205", condicion: "nueva")
    assert_equal %w[LLMIPRI], codigos_en_tabla("existencias")
    assert_respuesta_aislada(@ajena.codigo, @ajena.nombre)
  end

  test "caja: buscar por medida trae todas las marcas, con la medida en la tarjeta, y nada de otra empresa" do
    iniciar_sesion(usuarios(:cajero))
    get pos_productos_path(cajas(:caja1), q: "205/55")
    assert_response :success
    assert_select "#pos-tarjetas button", 2
    assert_select "#pos-tarjetas button[aria-label=?]", "Agregar Llanta Michelin Primacy"
    assert_select "#pos-tarjetas button[aria-label=?]", "Agregar Llanta Hankook Ventus"
    assert_select "#pos-tarjetas", text: /205\/55R16/
    assert_respuesta_aislada(@ajena.codigo, @ajena.nombre)

    get pos_productos_path(cajas(:caja1), q: "215/60")
    assert_select "#pos-tarjetas button", 1
    assert_select "#pos-tarjetas button", text: /Usada/

    # El modelo, con el tenant de la otra empresa, tampoco ve las de esta.
    con_tenant(empresas(:secundaria)) { assert_equal [ "LLAJENA" ], Producto.buscar("205/55").pluck(:codigo) }
  end

  test "buscar por medida escapa % y _ y con_medida ignora un texto vacío" do
    con_tenant(empresas(:principal)) do
      assert_empty Producto.buscar("205%16").pluck(:codigo)
      assert_equal Producto.count, Producto.con_medida("  ").count
      assert_equal %w[LUFS01], Producto.con_medida("215/60").pluck(:codigo)
      assert_equal %w[LUFS01], Producto.con_condicion("usada").pluck(:codigo)
      assert_equal Producto.count, Producto.con_condicion(nil).count
    end
  end
end
