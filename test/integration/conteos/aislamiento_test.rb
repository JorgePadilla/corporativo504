require "test_helper"

# Aislamiento entre empresas en los conteos: los de B (Ferretería La Segunda) no se ven, no se abren (404) y no se
# escriben; un producto o una bodega de B no entran a un conteo de A.
class ConteosAislamientoTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper
  include ConteosPruebasHelper

  setup do
    @bodega_b = bodegas(:segunda)
    @clavos = productos(:clavos)
    kardex!(@bodega_b, @clavos, :compra, 40_000, costo_unit_centavos: 2_500)
    @conteo_b = abrir_conteo!(@bodega_b, usuarios(:cajero_segunda), nota: "Conteo secreto de la Segunda")
    contar!(@conteo_b, @clavos.codigo, veces: 2)
    @linea_b = lineas_de(@conteo_b).values.first
    @conteo_a = abrir_conteo!(bodegas(:centro), usuarios(:admin))
  end

  test "modelos aislados" do
    assert_aislado(ConteoInventario, propia: empresas(:principal), ajena: empresas(:secundaria))
    assert_aislado(ConteoLinea, propia: empresas(:principal), ajena: empresas(:secundaria))
  end

  test "pantallas de A no muestran nada de B" do
    iniciar_sesion(usuarios(:admin))
    textos_b = [ @clavos.nombre, @clavos.codigo, @bodega_b.nombre, "Conteo secreto de la Segunda", @conteo_b.referencia ]
    get inventario_conteos_path
    assert_respuesta_aislada(*textos_b)
    get new_inventario_conteo_path
    assert_respuesta_aislada(*textos_b)
    get inventario_conteo_path(@conteo_a)
    assert_respuesta_aislada(*textos_b)
    get root_path
    assert_respuesta_aislada(*textos_b)
  end

  test "ids de B dan 404 y no se escriben; un producto o bodega de B no entra a un conteo de A" do
    iniciar_sesion(usuarios(:admin))
    get inventario_conteo_path(@conteo_b)
    assert_response :not_found
    get inventario_conteo_path(@conteo_b, format: :xlsx)
    assert_response :not_found
    post inventario_conteo_lineas_path(@conteo_b), params: { codigo: @clavos.codigo }, headers: { "Accept" => "application/json" }
    assert_response :not_found
    patch inventario_conteo_linea_path(@conteo_b, @linea_b), params: { cantidad: "99" }
    assert_response :not_found
    %i[cerrar aplicar cancelar].each do |accion|
      patch public_send(:"#{accion}_inventario_conteo_path", @conteo_b)
      assert_response :not_found
    end
    # La línea de B con el conteo de A
    patch inventario_conteo_linea_path(@conteo_a, @linea_b), params: { cantidad: "99" }
    assert_response :not_found
    assert_equal 2_000, @linea_b.reload.contado_milesimas
    assert @conteo_b.reload.estado_abierto?

    # Producto de B en un conteo de A: por código o por id, no existe
    post inventario_conteo_lineas_path(@conteo_a), params: { codigo: @clavos.codigo }, headers: { "Accept" => "application/json" }
    assert_response :unprocessable_entity
    post inventario_conteo_lineas_path(@conteo_a), params: { producto_id: @clavos.id }, headers: { "Accept" => "application/json" }
    assert_response :unprocessable_entity
    assert_empty lineas_de(@conteo_a)

    # Abrir un conteo en la bodega de B
    assert_no_difference -> { sin_tenant { ConteoInventario.count } } do
      post inventario_conteos_path, params: { inventario_conteo_apertura: { bodega_id: @bodega_b.id } }
    end
    assert_response :unprocessable_entity

    # Cerrar el conteo de A no toma existencias de B
    patch cerrar_inventario_conteo_path(@conteo_a)
    assert_empty lineas_de(@conteo_a).keys & [ @clavos.id ]
  end
end
