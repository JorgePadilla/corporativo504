require "test_helper"

# docs/DECISIONES.md: "Módulo inventario (Pro y Total): existencias, costos, bodegas, kardex...". "Productos bajo el
# mínimo" del panel se pinta con la misma política que /inventario/existencias (ExistenciaPolicy#index?) y solo con
# las bodegas de las tiendas que tienen el módulo inventario.
class Reportes::PanelModulosTest < ActionDispatch::IntegrationTest
  test "plan Básico (sin módulo inventario): el panel no muestra existencias" do
    membresias(:cajero_segunda).update!(rol: "admin")
    con_tenant(empresas(:secundaria)) do
      productos(:clavos).update!(stock_minimo_milesimas: 10_000)
      Existencia.create!(bodega: bodegas(:segunda), producto: productos(:clavos), cantidad_milesimas: 3_000)
    end
    iniciar_sesion(usuarios(:cajero_segunda))

    get inventario_existencias_path
    assert_response :forbidden

    get root_path
    assert_response :success
    assert_select "#bajo-minimo", count: 0
    assert_no_match bodegas(:segunda).nombre, css_select("main").text
  end

  test "empresa mixta: la bodega de la tienda sin módulo inventario no sale en el panel" do
    tiendas(:norte).update!(modulos: {})
    con_tenant(empresas(:principal)) do
      productos(:arroz).update!(stock_minimo_milesimas: 10_000)
      Existencia.create!(bodega: bodegas(:norte), producto: productos(:arroz), cantidad_milesimas: 1_000)
      Existencia.create!(bodega: bodegas(:centro), producto: productos(:arroz), cantidad_milesimas: 2_000)
    end
    iniciar_sesion(usuarios(:admin))

    get inventario_existencias_path
    assert_no_match bodegas(:norte).nombre, response.body # existencias ya lo filtra

    get root_path
    assert_select "#tabla-bajo-minimo", text: /#{Regexp.escape(bodegas(:centro).nombre)}/
    assert_select "#tabla-bajo-minimo", text: /#{Regexp.escape(bodegas(:norte).nombre)}/, count: 0
    assert_respuesta_aislada(bodegas(:segunda).nombre)
  end
end
