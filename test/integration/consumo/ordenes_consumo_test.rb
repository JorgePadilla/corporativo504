require "test_helper"

# Pantallas de órdenes de consumo (/inventario/consumos): permisos, aislamiento, parámetros raros, doble envío,
# listado con filtro por mes o rango y detalle con costo.
class ConsumoOrdenesConsumoTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper

  setup do
    kardex!(bodegas(:centro), productos(:arroz), :compra, 50_000, costo_unit_centavos: 1_700)
    kardex!(bodegas(:centro), productos(:frijol), :compra, 30_000, costo_unit_centavos: 2_000)
  end

  def parametros(lineas: nil, nota: "Limpiezas de la semana", bodega_id: bodegas(:centro).id, token: nil)
    lineas ||= { "0" => { producto_id: productos(:arroz).id, cantidad: "2" },
                 "1733500000000" => { producto_id: "", cantidad: "" },
                 "1733500000001" => { producto_id: productos(:frijol).id, cantidad: "1.5" } }
    { inventario_consumo: { bodega_id: bodega_id, nota: nota, token: token, lineas: lineas }.compact }
  end

  def ordenes = sin_tenant { OrdenConsumo.count }

  test "cajero y supervisor reciben 403 en cada pantalla y en el envío; no se crea nada" do
    orden = con_tenant(empresas(:principal)) do
      OrdenConsumo.registrar!(bodega: bodegas(:centro), usuario: usuarios(:admin), nota: "Previa",
                              lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ]).orden
    end
    %i[cajero supervisor].each do |rol|
      iniciar_sesion(usuarios(rol))
      # Una orden que no existe también es 403 (no 404): sin permiso no se sabe qué números existen.
      [ inventario_consumos_path, new_inventario_consumo_path, inventario_consumo_path(orden),
        inventario_consumo_path(id: 999_999) ].each do |ruta|
        get ruta
        assert_response :forbidden, "#{rol}: #{ruta}"
      end
      assert_no_difference -> { ordenes } do
        post inventario_consumos_path, params: parametros
      end
      assert_response :forbidden
      get inventario_root_path
      assert_select "#menu-inventario a", text: "Consumo interno", count: 0
      cerrar_sesion
    end
  end

  test "plan sin inventario: 403 aunque sea admin" do
    membresias(:cajero_segunda).update!(rol: "admin")
    iniciar_sesion(usuarios(:cajero_segunda))
    [ inventario_consumos_path, new_inventario_consumo_path ].each do |ruta|
      get ruta
      assert_response :forbidden, ruta
    end
  end

  test "el bodeguero registra una orden: redirige al detalle, con costo, y las filas vacías se ignoran" do
    iniciar_sesion(usuarios(:bodeguero))
    get inventario_root_path
    assert_select "#menu-inventario a[href=?]", inventario_consumos_path, text: "Consumo interno"
    get new_inventario_consumo_path
    assert_response :success
    assert_select "select[name='inventario_consumo[bodega_id]'] option", text: /Bodega Centro/

    assert_difference -> { ordenes } => 1, -> { sin_tenant { MovimientoInventario.tipo_consumo.count } } => 2 do
      post inventario_consumos_path, params: parametros
    end
    orden = sin_tenant { OrdenConsumo.last }
    assert_redirected_to inventario_consumo_path(orden)
    follow_redirect!
    assert_select "#notice", text: /OC-000001 registrada en Bodega Centro: 2 productos rebajados/
    assert_select "#lineas-orden tbody tr", 2
    # 2 × 17.00 + 1.5 × 20.00 = 64.00
    assert_select "#costo-total", "L 64.00"
    assert_select "button[data-action='inventario--imprimir-consumo#imprimir']", "Imprimir"
    assert_equal 48_000, existencia(bodegas(:centro), productos(:arroz))
  end

  test "un error deja el formulario con las filas, cada error junto a su fila y nada guardado" do
    iniciar_sesion(usuarios(:bodeguero))
    lineas = { "0" => { producto_id: productos(:arroz).id, cantidad: "2" },
               "5" => { producto_id: "", cantidad: "" },
               "9" => { producto_id: productos(:frijol).id, cantidad: "1,5" } }
    assert_no_difference -> { ordenes } do
      post inventario_consumos_path, params: parametros(lineas: lineas, nota: "")
    end
    assert_response :unprocessable_entity
    assert_select "#errores", text: /Motivo no puede estar en blanco/
    assert_select "#errores", text: /Revise las líneas marcadas/
    assert_select "[data-inventario--lineas-target=lista] [data-inventario--lineas-target=fila]", 2
    assert_select "input[name='inventario_consumo[lineas][0][cantidad]'][value='2']"
    assert_select "input[name='inventario_consumo[lineas][1][cantidad]'][value='1,5'][aria-invalid=true]"
    assert_select "[data-inventario--lineas-target=lista] [data-inventario--lineas-target=fila]:nth-child(2) [data-error=cantidad]",
                  text: /use punto para los decimales/
    assert_select "[data-inventario--lineas-target=lista] [data-inventario--lineas-target=fila]:first-child [data-error]", 0
  end

  test "parámetros malformados responden 400, nunca 500" do
    iniciar_sesion(usuarios(:bodeguero))
    [ { inventario_consumo: "x" },
      { inventario_consumo: { bodega_id: bodegas(:centro).id, nota: "N", lineas: "x" } },
      { inventario_consumo: { bodega_id: bodegas(:centro).id, nota: "N", lineas: [ "x" ] } },
      { inventario_consumo: { bodega_id: bodegas(:centro).id, nota: "N", lineas: { "0" => "x" } } },
      { inventario_consumo: { bodega_id: bodegas(:centro).id, nota: "N", lineas: { "0" => { producto_id: [ "1" ], cantidad: "1" } } } },
      { inventario_consumo: { bodega_id: bodegas(:centro).id, nota: "N", lineas: { "0" => { producto_id: "1", cantidad: { a: "1" } } } } },
      { inventario_consumo: { bodega_id: bodegas(:centro).id, nota: "N", lineas: { "0" => { producto_id: "1", costo: "1" } } } } ].each do |cuerpo|
      post inventario_consumos_path, params: cuerpo
      assert_response :bad_request, cuerpo.inspect
    end
    post inventario_consumos_path
    assert_response :bad_request
    assert_equal 0, ordenes

    # Un campo del encabezado como lista se descarta (como params.expect en los otros formularios).
    post inventario_consumos_path, params: { inventario_consumo: { bodega_id: [ bodegas(:centro).id ], nota: "N" } }
    assert_response :unprocessable_entity
    post inventario_consumos_path, params: { inventario_consumo: { bodega_id: [ bodegas(:centro).id ], nota: [ "N" ] } }
    assert_response :bad_request

    # Sin líneas (el campo no llegó) es un error del formulario, no del protocolo.
    post inventario_consumos_path, params: { inventario_consumo: { bodega_id: bodegas(:centro).id, nota: "N" } }
    assert_response :unprocessable_entity
    assert_select "#errores", text: /Agregue al menos una línea/
  end

  test "doble envío del mismo formulario: la segunda vez muestra la orden ya registrada" do
    iniciar_sesion(usuarios(:bodeguero))
    get new_inventario_consumo_path
    token = css_select("input[name='inventario_consumo[token]']").first["value"]
    assert_match(/\A[A-Za-z0-9_-]{16,64}\z/, token)

    post inventario_consumos_path, params: parametros(token: token)
    orden = sin_tenant { OrdenConsumo.last }
    assert_no_difference -> { ordenes } do
      post inventario_consumos_path, params: parametros(token: token)
    end
    assert_redirected_to inventario_consumo_path(orden)
    follow_redirect!
    assert_select "#notice", text: /OC-000001 ya estaba registrada/
    assert_equal 48_000, existencia(bodegas(:centro), productos(:arroz)), "se rebajó una sola vez"

    # Otro formulario (otro token) sí es otra orden.
    post inventario_consumos_path, params: parametros(token: SecureRandom.urlsafe_base64(24))
    assert_equal 2, ordenes
  end

  test "mismo token con otros insumos (volvió atrás y cambió la orden): no redirige en silencio ni pierde la orden" do
    iniciar_sesion(usuarios(:bodeguero))
    token = SecureRandom.urlsafe_base64(24)
    post inventario_consumos_path, params: parametros(token: token)
    assert_equal 1, ordenes

    otra = { "0" => { producto_id: productos(:frijol).id, cantidad: "3" } }
    assert_no_difference -> { ordenes } do
      post inventario_consumos_path, params: parametros(token: token, lineas: otra, nota: "Turno de la tarde")
    end
    assert_response :unprocessable_entity
    assert_select "#errores", text: /Este formulario ya registró la orden OC-000001/
    assert_select "input[name='inventario_consumo[lineas][0][cantidad]'][value='3']"
    nuevo = css_select("input[name='inventario_consumo[token]']").first["value"]
    refute_equal token, nuevo

    post inventario_consumos_path, params: parametros(token: nuevo, lineas: otra, nota: "Turno de la tarde")
    assert_equal 2, ordenes
    assert_equal 25_500, existencia(bodegas(:centro), productos(:frijol)), "1.5 de la primera + 3 de la segunda"
  end

  test "ids de otra empresa: bodega, producto y orden ajenos no se usan ni se ven" do
    kardex!(bodegas(:segunda), productos(:clavos), :compra, 10_000, costo_unit_centavos: 2_500)
    ajena = con_tenant(empresas(:secundaria)) do
      OrdenConsumo.registrar!(bodega: bodegas(:segunda), usuario: usuarios(:cajero_segunda), nota: "Secreto de Guamilito",
                              lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ]).orden
    end

    iniciar_sesion(usuarios(:bodeguero))
    get inventario_consumo_path(ajena)
    assert_response :not_found

    post inventario_consumos_path, params: parametros(bodega_id: bodegas(:segunda).id)
    assert_response :unprocessable_entity
    post inventario_consumos_path, params: parametros(lineas: { "0" => { producto_id: productos(:clavos).id, cantidad: "1" } })
    assert_response :unprocessable_entity
    assert_select "[data-error=producto]", text: /no existe o está inactivo/
    assert_equal 1, ordenes

    post inventario_consumos_path, params: parametros
    get inventario_consumos_path
    assert_respuesta_aislada("Secreto de Guamilito", bodegas(:segunda).nombre, usuarios(:cajero_segunda).nombre)
    assert_select "#ordenes-consumo tbody tr", 1
  end

  test "el listado se limita a las bodegas de la membresía; la orden de otra tienda da 404" do
    kardex!(bodegas(:norte), productos(:arroz), :compra, 5_000, costo_unit_centavos: 1_700)
    norte = con_tenant(empresas(:principal)) do
      OrdenConsumo.registrar!(bodega: bodegas(:norte), usuario: usuarios(:admin), nota: "Consumo del norte",
                              lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ]).orden
    end
    membresias(:bodeguero).update!(tienda: tiendas(:centro))
    iniciar_sesion(usuarios(:bodeguero))

    get inventario_consumos_path
    assert_response :success
    assert_select "#ordenes-consumo", 0
    assert_select "[data-ilustracion]" # estado vacío con ilustración de Flowbite
    assert_no_match "Consumo del norte", response.body
    get inventario_consumo_path(norte)
    assert_response :not_found
    post inventario_consumos_path, params: parametros(bodega_id: bodegas(:norte).id)
    assert_response :unprocessable_entity
  end

  test "listado: número, fecha de Honduras, bodega, usuario, líneas, costo y nota; filtro por mes y por rango" do
    viejo = con_tenant(empresas(:principal)) do
      OrdenConsumo.registrar!(bodega: bodegas(:centro), usuario: usuarios(:admin), nota: "Noviembre",
                              lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ]).orden
    end
    # 30 de noviembre a las 23:30 de Honduras = 1 de diciembre 05:30 UTC.
    sin_tenant { viejo.update_columns(created_at: Time.utc(2026, 12, 1, 5, 30)) }
    iniciar_sesion(usuarios(:bodeguero))
    post inventario_consumos_path, params: parametros

    get inventario_consumos_path
    assert_response :success
    assert_select "#ordenes-consumo tbody tr", 1
    assert_select "#ordenes-consumo", text: /OC-000002/
    assert_select "#ordenes-consumo", text: /Bodega Centro/
    assert_select "#ordenes-consumo", text: /#{usuarios(:bodeguero).nombre}/
    assert_select "#ordenes-consumo", text: /L 64\.00/
    assert_select "#ordenes-consumo", text: /Limpiezas de la semana/
    assert_select "#ordenes-consumo td", text: /\A\s*2\s*\z/

    get inventario_consumos_path(mes: "2026-11")
    assert_select "#ordenes-consumo tbody tr", 1
    assert_select "#ordenes-consumo", text: /OC-000001/
    assert_select "#ordenes-consumo", text: %r{30/11/2026 23:30}

    get inventario_consumos_path(desde: "2026-12-01", hasta: "2026-12-01")
    assert_select "#ordenes-consumo", 0, "el 1 de diciembre UTC es 30 de noviembre en Honduras"
    get inventario_consumos_path(desde: "2026-11-30", hasta: "2026-11-01") # al revés: se ordena
    assert_select "#ordenes-consumo tbody tr", 1

    [ { mes: "2026-13" }, { mes: [ "x" ] }, { desde: "abc", hasta: "2026-02-31" }, { pagina: "99999999999999999999" },
      { bodega_id: "x" } ].each do |filtro|
      get inventario_consumos_path(filtro)
      assert_response :success, filtro.inspect
    end
  end

  test "el kardex del producto muestra el consumo y enlaza a su orden" do
    iniciar_sesion(usuarios(:bodeguero))
    post inventario_consumos_path, params: parametros
    orden = sin_tenant { OrdenConsumo.last }

    get inventario_producto_kardex_path(productos(:arroz))
    assert_select "#kardex", text: /Consumo interno/
    assert_select "#kardex a[href=?]", inventario_consumo_path(orden), text: "OC-000001"

    # El supervisor ve el kardex pero no las órdenes: la referencia va sin enlace.
    cerrar_sesion
    iniciar_sesion(usuarios(:supervisor))
    get inventario_producto_kardex_path(productos(:arroz))
    assert_select "#kardex", text: /OC-000001/
    assert_select "#kardex a[href=?]", inventario_consumo_path(orden), 0
  end
end
