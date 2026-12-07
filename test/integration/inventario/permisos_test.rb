require "test_helper"

# Matriz de permisos del inventario (docs/DECISIONES.md): bodeguero y admin gestionan; el supervisor ve existencias
# y kardex; el cajero solo ve productos y precios. Cada rol excluido recibe 403 en cada pantalla y en cada envío.
class Inventario::PermisosTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper

  ROLES = %i[admin supervisor cajero bodeguero].freeze

  # [verbo, ruta, roles que pueden]
  def rutas
    arroz = productos(:arroz)
    centro = bodegas(:centro)
    norte = bodegas(:norte)
    [
      [ :get, inventario_root_path, %i[admin supervisor cajero bodeguero] ],
      [ :get, inventario_productos_path, %i[admin supervisor cajero bodeguero] ],
      [ :get, new_inventario_producto_path, %i[admin bodeguero] ],
      [ :post, inventario_productos_path, %i[admin bodeguero],
        { producto: { codigo: "NUEVO-1", nombre: "Nuevo", unidad: "UND", precio_lempiras: "10", tipo_isv: "g15" } } ],
      [ :get, edit_inventario_producto_path(arroz), %i[admin bodeguero] ],
      [ :patch, inventario_producto_path(arroz), %i[admin bodeguero], { producto: { nombre: "Arroz cambiado" } } ],
      [ :get, inventario_producto_kardex_path(arroz), %i[admin supervisor bodeguero] ],
      [ :get, inventario_producto_etiquetas_path(arroz), %i[admin supervisor bodeguero] ],
      [ :get, inventario_existencias_path, %i[admin supervisor bodeguero] ],
      [ :get, inventario_bodegas_path, %i[admin supervisor bodeguero] ],
      [ :get, new_inventario_bodega_path, %i[admin] ],
      [ :post, inventario_bodegas_path, %i[admin], { bodega: { nombre: "Bodega nueva", tienda_id: tiendas(:centro).id } } ],
      [ :get, edit_inventario_bodega_path(centro), %i[admin] ],
      [ :patch, inventario_bodega_path(centro), %i[admin], { bodega: { nombre: "Centro cambiada" } } ],
      [ :get, new_inventario_compra_path, %i[admin bodeguero] ],
      [ :post, inventario_compras_path, %i[admin bodeguero],
        { inventario_compra: { bodega_id: centro.id, proveedor: "X", lineas: { "0" => { producto_id: arroz.id, cantidad: "1", costo: "17" } } } } ],
      [ :get, new_inventario_traslado_path, %i[admin bodeguero] ],
      [ :post, inventario_traslados_path, %i[admin bodeguero],
        { inventario_traslado: { bodega_origen_id: centro.id, bodega_destino_id: norte.id, producto_id: arroz.id, cantidad: "1" } } ],
      [ :get, new_inventario_ajuste_path, %i[admin bodeguero] ],
      [ :post, inventario_ajustes_path, %i[admin bodeguero],
        { inventario_ajuste: { bodega_id: centro.id, producto_id: arroz.id, sentido: "sumar", cantidad: "1", nota: "Conteo" } } ]
    ]
  end

  ROLES.each do |rol|
    test "#{rol}: lo que la matriz le permite responde y lo demás es 403" do
      iniciar_sesion(usuarios(rol))
      kardex!(bodegas(:centro), productos(:arroz), :compra, 10_000, costo_unit_centavos: 1_700)

      rutas.each do |verbo, ruta, permitidos, parametros|
        public_send(verbo, ruta, params: parametros || {})
        if permitidos.include?(rol)
          assert_includes [ 200, 302, 303 ], response.status, "#{rol} debería poder #{verbo.upcase} #{ruta}"
        else
          assert_response :forbidden, "#{rol} no debería poder #{verbo.upcase} #{ruta}"
        end
      end
    end
  end

  test "un cajero no puede ajustar inventario: 403 y el kardex no cambia" do
    iniciar_sesion(usuarios(:cajero))

    assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      post inventario_ajustes_path, params: { inventario_ajuste: { bodega_id: bodegas(:centro).id, producto_id: productos(:arroz).id,
                                                                   sentido: "restar", cantidad: "5", nota: "Intento" } }
    end
    assert_response :forbidden
    assert_select "h2", "Acceso denegado"
  end

  test "el cajero ve productos y precios, sin costo, existencias ni kardex" do
    kardex!(bodegas(:centro), productos(:arroz), :compra, 10_000, costo_unit_centavos: 1_700)
    iniciar_sesion(usuarios(:cajero))
    get inventario_root_path

    assert_response :success
    assert_select "#productos", text: /Arroz Progreso 1 lb/
    assert_select "#productos", text: /L 21\.50/
    assert_select "#productos th", text: "Costo", count: 0
    assert_select "#productos th", text: "Existencia", count: 0
    assert_select "#valor-inventario", count: 0
    assert_select "a", text: "Kardex", count: 0
    assert_select "a", text: "Editar", count: 0
    assert_select "a", text: "+ Nuevo producto", count: 0
    assert_select "a", text: "Ajuste", count: 0
  end

  test "el supervisor ve existencias y kardex pero no los botones de movimientos" do
    iniciar_sesion(usuarios(:supervisor))
    get inventario_existencias_path

    assert_response :success
    assert_select "a", text: "Compra", count: 0
    assert_select "a", text: "Traslado entre bodegas", count: 0
    assert_select "a", text: "Ajuste", count: 0
    assert_select "#existencias a", text: "Kardex"
  end
end
