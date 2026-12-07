require "test_helper"

# Pantallas del frente servicios: el campo "servicio" del producto, el catálogo, la receta (permisos, aislamiento y
# entradas malformadas) y que existencias, selectores de movimientos y la caja traten bien a los servicios.
class ServiciosRecetasTest < ActionDispatch::IntegrationTest
  include ServiciosPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @guantes = insumo!("GUANTE-M", "Guantes de nitrilo (par)", costo: 450)
    @brocha = insumo!("BROCHA-01", "Brocha de profilaxis", costo: 1_200)
    @limpieza = servicio!("LIMP-01", "Limpieza dental", precio: 80_000)
  end

  def receta_de(servicio) = sin_tenant { servicio.receta_items.order(:id).pluck(:insumo_id, :cantidad_milesimas) }

  def guardar_receta(servicio, lineas)
    patch inventario_servicio_receta_path(servicio),
          params: { receta: { enviada: "1", lineas: lineas.each_with_index.to_h { |(insumo, cantidad), i| [ i.to_s, { insumo: insumo, cantidad: cantidad } ] } } }
  end

  # --- Producto ---

  test "el admin crea un servicio desde el formulario: se ignora el stock mínimo y sale con su badge en el catálogo" do
    iniciar_sesion(usuarios(:admin))
    get new_inventario_producto_path
    assert_select "input[type=checkbox][name='producto[servicio]']"
    assert_select "label", text: /Es un servicio \(no lleva inventario\)/

    post inventario_productos_path, params: { producto: { codigo: "REST-01", nombre: "Restauración con resina", unidad: "UND",
                                                          precio_lempiras: "1200", tipo_isv: "exento", stock_minimo: "basura",
                                                          servicio: "1" } }
    assert_response :redirect
    restauracion = sin_tenant { Producto.find_by!(codigo: "REST-01") }
    assert_predicate restauracion, :servicio?
    assert_equal 0, restauracion.stock_minimo_milesimas

    get inventario_productos_path(q: "REST-01")
    assert_select "#productos td", text: /Restauración con resina\s*Servicio/
    assert_select "#productos a", text: "Receta"
    assert_select "#productos a", text: "Kardex", count: 0
  end

  test "pasar a servicio un producto con movimientos se rechaza con el motivo" do
    entrada!(@guantes, 1_000)
    iniciar_sesion(usuarios(:admin))
    patch inventario_producto_path(@guantes), params: { producto: { servicio: "1" } }
    assert_response :unprocessable_entity
    assert_select "#errores", text: /ya tiene movimientos de inventario/
    refute_predicate sin_tenant { @guantes.reload }, :servicio?
  end

  test "la edición del servicio enlaza a su receta; la de un bien no" do
    iniciar_sesion(usuarios(:admin))
    get edit_inventario_producto_path(@limpieza)
    assert_select "a[href='#{edit_inventario_servicio_receta_path(@limpieza)}']", minimum: 1
    get edit_inventario_producto_path(@guantes)
    assert_select "a[href='#{edit_inventario_servicio_receta_path(@guantes)}']", count: 0
  end

  # --- Receta ---

  test "el bodeguero arma la receta y la vuelve a ver; guardar reemplaza la anterior completa" do
    iniciar_sesion(usuarios(:bodeguero))
    get edit_inventario_servicio_receta_path(@limpieza)
    assert_response :success
    assert_select "h1", text: "Receta de Limpieza dental"
    assert_select "datalist#insumos option[value='GUANTE-M']"
    assert_select "datalist#insumos option[value='LIMP-01']", count: 0

    guardar_receta(@limpieza, [ [ "GUANTE-M", "2" ], [ "BROCHA-01", "1" ] ])
    assert_redirected_to edit_inventario_servicio_receta_path(@limpieza)
    assert_equal "Receta de Limpieza dental guardada: 2 insumos.", flash[:notice]
    assert_equal [ [ @guantes.id, 2_000 ], [ @brocha.id, 1_000 ] ], receta_de(@limpieza)

    follow_redirect!
    assert_select "input[name$='[insumo]'][value='GUANTE-M']"
    assert_select "input[name$='[cantidad]'][value='2']"
    assert_select "#costo-receta", text: /L 21\.00/ # 2 × 4.50 + 12.00

    guardar_receta(@limpieza, [ [ "BROCHA-01", "0.5" ] ])
    assert_equal [ [ @brocha.id, 500 ] ], receta_de(@limpieza)
  end

  test "una receta con errores vuelve con 422, lo que se escribió y la receta guardada intacta" do
    sin_tenant { RecetaItem.create!(empresa: @empresa, producto: @limpieza, insumo: @guantes, cantidad_milesimas: 2_000) }
    iniciar_sesion(usuarios(:admin))

    guardar_receta(@limpieza, [ [ "BROCHA-01", "1" ], [ "BROCHA-01", "2" ], [ "NO-EXISTE", "1,5" ] ])
    assert_response :unprocessable_entity
    assert_select "#errores li", text: "Fila 2: Brocha de profilaxis ya está en la fila 1; sume las cantidades en una sola."
    assert_select "#errores li", text: "Fila 3: no hay un producto con el código “NO-EXISTE”."
    assert_select "input[name$='[insumo]'][value='NO-EXISTE']"
    assert_select "input[name$='[cantidad]'][value='1,5']"
    assert_equal [ [ @guantes.id, 2_000 ] ], receta_de(@limpieza)
  end

  test "sin filas, la receta queda vacía" do
    sin_tenant { RecetaItem.create!(empresa: @empresa, producto: @limpieza, insumo: @guantes, cantidad_milesimas: 2_000) }
    iniciar_sesion(usuarios(:admin))
    patch inventario_servicio_receta_path(@limpieza), params: { receta: { enviada: "1" } }
    assert_redirected_to edit_inventario_servicio_receta_path(@limpieza)
    assert_empty receta_de(@limpieza)
  end

  test "el editor marca un insumo que se desactivó después" do
    sin_tenant { RecetaItem.create!(empresa: @empresa, producto: @limpieza, insumo: @guantes, cantidad_milesimas: 2_000) }
    con_tenant(@empresa) { @guantes.update!(activo: false) }
    iniciar_sesion(usuarios(:admin))
    get edit_inventario_servicio_receta_path(@limpieza)
    assert_select "[data-fila-receta]", text: /Inactivo: cámbielo por otro/
  end

  test "un producto que no es servicio no tiene receta (404)" do
    iniciar_sesion(usuarios(:admin))
    get edit_inventario_servicio_receta_path(@guantes)
    assert_response :not_found
  end

  test "parámetros malformados responden 400 y no cambian la receta" do
    iniciar_sesion(usuarios(:admin))
    [ { receta: "x" }, { receta: { lineas: "x" } }, { receta: { lineas: { "0" => "x" } } },
      { receta: { lineas: { "0" => { insumo: [ "GUANTE-M" ], cantidad: "1" } } } }, {} ].each do |parametros|
      patch inventario_servicio_receta_path(@limpieza), params: parametros
      assert_response :bad_request, "con #{parametros.inspect}"
    end
    assert_empty receta_de(@limpieza)
  end

  test "cajero y supervisor no ven ni editan recetas (403)" do
    %i[cajero supervisor].each do |rol|
      iniciar_sesion(usuarios(rol))
      get edit_inventario_servicio_receta_path(@limpieza)
      assert_response :forbidden, "#{rol} GET"
      guardar_receta(@limpieza, [ [ "GUANTE-M", "2" ] ])
      assert_response :forbidden, "#{rol} PATCH"
      get inventario_productos_path(q: "LIMP-01")
      assert_select "a", text: "Receta", count: 0
      cerrar_sesion
    end
    assert_empty receta_de(@limpieza)
  end

  test "aislamiento: la receta de otra empresa da 404 y su insumo no se encuentra" do
    ajeno = servicio!("OTRO-SERV", "Servicio de la Ferretería", empresa: empresas(:secundaria))
    iniciar_sesion(usuarios(:admin))

    get edit_inventario_servicio_receta_path(ajeno)
    assert_response :not_found
    patch inventario_servicio_receta_path(ajeno), params: { receta: { enviada: "1" } }
    assert_response :not_found

    guardar_receta(@limpieza, [ [ productos(:clavos).codigo, "1" ] ])
    assert_response :unprocessable_entity
    assert_empty receta_de(@limpieza)

    get edit_inventario_servicio_receta_path(@limpieza)
    assert_respuesta_aislada productos(:clavos).nombre, "Servicio de la Ferretería"
  end

  # --- Inventario sin servicios ---

  test "existencias y los selectores de compras, traslados y ajustes no ofrecen servicios" do
    iniciar_sesion(usuarios(:admin))
    get inventario_existencias_path
    assert_response :success
    assert_no_match "Limpieza dental", response.body
    get inventario_existencias_path(bajo_minimo: "1")
    assert_no_match "Limpieza dental", response.body

    [ new_inventario_compra_path, new_inventario_traslado_path, new_inventario_ajuste_path ].each do |ruta|
      get ruta, params: { buscar: "Limpieza" }
      assert_response :success
      assert_select "select[name$='[producto_id]'] option", text: /Limpieza dental/, count: 0
    end

    post inventario_ajustes_path, params: { inventario_ajuste: { bodega_id: bodegas(:centro).id, producto_id: @limpieza.id,
                                                                 sentido: "sumar", cantidad: "1", nota: "Prueba" } }
    assert_response :unprocessable_entity
    assert_equal 0, sin_tenant { MovimientoInventario.where(producto: @limpieza).count }
  end

  # --- Caja ---

  test "la caja encuentra el servicio y en lugar del stock dice Servicio" do
    iniciar_sesion(usuarios(:cajero))
    get pos_productos_path(cajas(:caja1), q: "Limpieza")
    assert_response :success
    assert_select "#pos-tarjetas button", text: /Limpieza dental\s*Servicio/
  end

  test "el panel Venta lista avisa los insumos que quedaron en negativo" do
    sin_tenant { RecetaItem.create!(empresa: @empresa, producto: @limpieza, insumo: @guantes, cantidad_milesimas: 2_000) }
    iniciar_sesion(usuarios(:cajero))
    get pos_venta_path(cajas(:caja1))
    token = css_select("input[name=token_cobro]").first["value"]

    post pos_cobros_path(cajas(:caja1)), params: { lineas: { "0" => { producto_id: @limpieza.id, cantidad: "1" } },
                                                   forma: "efectivo", token_cobro: token }
    assert_response :see_other
    follow_redirect!
    assert_select "#aviso-stock", text: /Guantes de nitrilo \(par\) \(-2 UND\)/
  end
end
