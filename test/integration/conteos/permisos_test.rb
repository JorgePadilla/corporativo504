require "test_helper"

# Matriz de los conteos: contar_inventario (admin, supervisor, bodeguero) abre, escanea, cierra y cancela;
# aplicar_conteo (solo admin) aplica. El cajero no entra a nada. El supervisor limitado a la Tienda Centro no ve el
# conteo de la Bodega Norte (404).
class ConteosPermisosTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper
  include ConteosPruebasHelper

  ROLES = %i[admin supervisor cajero bodeguero].freeze
  CONTAR = %i[admin supervisor bodeguero].freeze

  setup do
    kardex!(bodegas(:centro), productos(:arroz), :compra, 10_000, costo_unit_centavos: 1_700)
  end

  ROLES.each do |rol|
    test "#{rol}: lo que la matriz le permite responde y lo demás es 403" do
      abierto = abrir_conteo!(bodegas(:centro), usuarios(:admin))
      linea = contar!(abierto, "7421000000017").linea
      otro = abrir_conteo!(bodegas(:centro), usuarios(:admin)) # para cancelar (se salta la regla de un abierto a propósito)
      cerrado = abrir_conteo!(bodegas(:centro), usuarios(:admin))
      contar!(cerrado, "7421000000017", veces: 2)
      cerrar_conteo!(cerrado)
      iniciar_sesion(usuarios(rol))

      [
        [ :get, inventario_conteos_path, CONTAR ],
        [ :get, new_inventario_conteo_path, CONTAR ],
        [ :get, inventario_conteo_path(abierto), CONTAR ],
        [ :get, inventario_conteo_path(cerrado), CONTAR ],
        [ :get, inventario_conteo_path(cerrado, format: :xlsx), CONTAR ],
        [ :get, inventario_conteo_path(cerrado, format: :pdf), CONTAR ],
        [ :post, inventario_conteo_lineas_path(abierto), CONTAR, { codigo: "7421000000017" } ],
        [ :patch, inventario_conteo_linea_path(abierto, linea), CONTAR, { cantidad: "3" } ],
        [ :patch, cancelar_inventario_conteo_path(otro), CONTAR ],
        [ :patch, cerrar_inventario_conteo_path(abierto), CONTAR ],
        [ :patch, aplicar_inventario_conteo_path(cerrado), %i[admin] ],
        [ :post, inventario_conteos_path, CONTAR, { inventario_conteo_apertura: { bodega_id: bodegas(:centro).id } } ] # ya no hay uno abierto ahí
      ].each do |verbo, ruta, permitidos, parametros|
        public_send(verbo, ruta, params: parametros || {})
        if permitidos.include?(rol)
          assert_includes [ 200, 302, 303 ], response.status, "#{rol} debería poder #{verbo.upcase} #{ruta}"
        else
          assert_response :forbidden, "#{rol} no debería poder #{verbo.upcase} #{ruta}"
        end
      end

      ajustes = sin_tenant { MovimientoInventario.tipo_ajuste.where(referencia: cerrado.referencia).count }
      assert_equal(rol == :admin ? 1 : 0, ajustes)
      assert_equal(CONTAR.include?(rol) ? "cerrado" : "abierto", abierto.reload.estado)
      assert_equal(CONTAR.include?(rol) ? 3_000 : 1_000, linea.reload.contado_milesimas)
    end
  end

  test "el cajero no ve el escaneo en JSON: 403 sin guardar nada" do
    conteo = abrir_conteo!(bodegas(:centro), usuarios(:admin))
    iniciar_sesion(usuarios(:cajero))
    post inventario_conteo_lineas_path(conteo), params: { codigo: "7421000000017" }, headers: { "Accept" => "application/json" }
    assert_response :forbidden
    assert_empty lineas_de(conteo)
  end

  test "supervisor de la Tienda Centro: el conteo de la Bodega Norte no existe para él y no puede abrir uno ahí" do
    norte = abrir_conteo!(bodegas(:norte), usuarios(:admin))
    iniciar_sesion(usuarios(:supervisor))

    get inventario_conteo_path(norte)
    assert_response :not_found
    post inventario_conteo_lineas_path(norte), params: { codigo: "7421000000017" }
    assert_response :not_found
    patch cerrar_inventario_conteo_path(norte)
    assert_response :not_found
    assert norte.reload.estado_abierto?

    get inventario_conteos_path
    assert_select "#conteos", text: /CONTEO-#{norte.id}/, count: 0
    get new_inventario_conteo_path
    assert_select "option", text: /Bodega Norte/, count: 0
    assert_no_difference -> { sin_tenant { ConteoInventario.count } } do
      post inventario_conteos_path, params: { inventario_conteo_apertura: { bodega_id: bodegas(:norte).id } }
    end
    assert_response :unprocessable_entity
  end

  test "sin el módulo inventario no hay conteos" do
    sin_tenant { Tienda.where(empresa: empresas(:principal)).find_each { |t| t.update!(modulos: {}) } }
    iniciar_sesion(usuarios(:admin))
    get inventario_conteos_path
    assert_response :forbidden
  end
end
