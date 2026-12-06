require "test_helper"

# Criterio de docs/PLAN.md: "Multi-tenant: Un usuario de la empresa A busca datos de la empresa B →
# No ve nada; una prueba automatizada lo confirma". A = principal, B = secundaria (Ferretería La Segunda).
class Inventario::AislamientoTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper

  setup do
    @clavos = productos(:clavos)
    @bodega_b = bodegas(:segunda)
    # Datos de B con kardex y existencias (las fixtures de movimientos están vacías).
    kardex!(@bodega_b, @clavos, :compra, 40_000, costo_unit_centavos: 2_500, proveedor: "Proveedor de la Segunda",
                                                  referencia: "COMPRA-B-77")
    @textos_de_b = [ @clavos.nombre, @clavos.codigo, @bodega_b.nombre, "Proveedor de la Segunda", "COMPRA-B-77",
                     tiendas(:segunda).nombre ]
  end

  test "buscar el producto de B en el catálogo y en existencias no muestra nada" do
    iniciar_sesion(usuarios(:admin))

    get inventario_productos_path(q: "Clavo")
    assert_select "#productos", text: /No hay productos con ese filtro/
    assert_respuesta_aislada(*@textos_de_b)

    get inventario_productos_path(q: @clavos.codigo, estado: "todos", categoria: @clavos.categoria)
    assert_respuesta_aislada(@clavos.nombre, @bodega_b.nombre)

    get inventario_existencias_path(q: "Clavo")
    assert_respuesta_aislada(*@textos_de_b)

    # Con el id de la bodega de B: se ignora y se ven solo las bodegas de A
    get inventario_existencias_path(bodega_id: @bodega_b.id)
    assert_select "#pestanas-bodega a", text: "Bodega Centro"
    assert_respuesta_aislada(*@textos_de_b)

    get inventario_bodegas_path
    assert_respuesta_aislada(*@textos_de_b)

    # El kardex de un producto de A, filtrado con la bodega de B, no trae movimientos de B
    get inventario_producto_kardex_path(productos(:arroz), bodega_id: @bodega_b.id)
    assert_respuesta_aislada(*@textos_de_b)
  end

  test "los ids de B no se abren (404) ni se escriben" do
    iniciar_sesion(usuarios(:admin))

    get edit_inventario_producto_path(@clavos)
    assert_response :not_found
    get inventario_producto_kardex_path(@clavos)
    assert_response :not_found
    get edit_inventario_bodega_path(@bodega_b)
    assert_response :not_found

    patch inventario_producto_path(@clavos), params: { producto: { nombre: "Robado" } }
    assert_response :not_found
    patch inventario_bodega_path(@bodega_b), params: { bodega: { nombre: "Robada" } }
    assert_response :not_found
    assert_equal "Clavo de 2 pulgadas (libra)", @clavos.reload.nombre
    assert_equal "Bodega Guamilito", @bodega_b.reload.nombre

    assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      post inventario_compras_path, params: { inventario_compra: { bodega_id: @bodega_b.id, producto_id: productos(:arroz).id,
                                                                   cantidad: "1", costo: "10", proveedor: "X" } }
      assert_response :unprocessable_entity
      post inventario_compras_path, params: { inventario_compra: { bodega_id: bodegas(:centro).id, producto_id: @clavos.id,
                                                                   cantidad: "1", costo: "10", proveedor: "X" } }
      assert_response :unprocessable_entity
      post inventario_traslados_path, params: { inventario_traslado: { bodega_origen_id: @bodega_b.id, bodega_destino_id: bodegas(:centro).id,
                                                                       producto_id: @clavos.id, cantidad: "1" } }
      assert_response :unprocessable_entity
      post inventario_ajustes_path, params: { inventario_ajuste: { bodega_id: @bodega_b.id, producto_id: @clavos.id,
                                                                   sentido: "restar", cantidad: "1", nota: "x" } }
      assert_response :unprocessable_entity
    end
    assert_equal 40_000, existencia(@bodega_b, @clavos)

    # Una bodega nueva no se puede colgar de una tienda de B
    assert_no_difference -> { sin_tenant { Bodega.count } } do
      post inventario_bodegas_path, params: { bodega: { nombre: "Intrusa", tienda_id: tiendas(:segunda).id } }
    end
    assert_response :unprocessable_entity
  end

  test "los formularios de movimientos no ofrecen productos ni bodegas de B" do
    iniciar_sesion(usuarios(:bodeguero))

    [ new_inventario_compra_path, new_inventario_traslado_path, new_inventario_ajuste_path ].each do |ruta|
      get ruta
      assert_select "option", text: /Arroz Progreso/
      assert_respuesta_aislada(*@textos_de_b)
    end
  end

  test "el dueño ve los datos de la empresa activa: en B ve los clavos y no los de A" do
    iniciar_sesion(usuarios(:dueno), empresa: empresas(:secundaria)) # cajero en B: solo catálogo

    get inventario_productos_path(q: "Clavo")
    assert_select "#productos", text: /Clavo de 2 pulgadas/
    assert_respuesta_aislada(productos(:arroz).nombre, productos(:cerveza).nombre, productos(:frijol).nombre)
  end

  test "modelos del inventario aislados (consultas de las pantallas)" do
    kardex!(bodegas(:centro), productos(:arroz), :compra, 1_000, costo_unit_centavos: 1_700)
    [ Producto, Bodega, Existencia, MovimientoInventario ].each do |modelo|
      assert_aislado(modelo, propia: empresas(:principal), ajena: empresas(:secundaria))
    end
    con_tenant(empresas(:principal)) do
      assert_empty Producto.buscar("Clavo")
      assert_equal 0, Producto.valor_en(Bodega.where(id: @bodega_b.id))
      assert_empty Producto.existencias_en(Bodega.all, [ @clavos.id ])
    end
  end

  test "supervisor de una tienda: solo las bodegas de su tienda" do
    kardex!(bodegas(:norte), productos(:arroz), :compra, 5_000, costo_unit_centavos: 1_700, proveedor: "Solo Norte")
    iniciar_sesion(usuarios(:supervisor)) # limitado a la Tienda Centro

    get inventario_bodegas_path
    assert_select "#bodegas", text: /Bodega Centro/
    assert_select "#bodegas", text: /Bodega Norte/, count: 0

    get inventario_producto_kardex_path(productos(:arroz))
    assert_respuesta_aislada("Solo Norte")
  end
end
