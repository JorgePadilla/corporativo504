require "application_system_test_case"

# Filtro de varias tiendas del cierre (frente reporte-tiendas): la casilla "Todas" marca y desmarca las tiendas
# (Stimulus reportes--tiendas) y el reporte se filtra con las casillas.
class Reportes::FiltroTiendasTest < ApplicationSystemTestCase
  setup do
    tiendas(:norte).update!(modulos: { "inventario" => true, "reportes" => true })
    norte = con_tenant(empresas(:principal)) do
      SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 0)
    end
    crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ])                          # Centro L 43.00
    crear_documento!(sesion: norte, lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 10_000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ])                          # Norte L 300.00
  end

  test "la casilla Todas marca y desmarca las tiendas, y el cierre se filtra" do
    iniciar_sesion(usuarios(:admin))
    visit reportes_cierre_path

    assert_selector "#total-facturas", text: "L 343.00"
    assert_selector "#ventas-por-tienda", text: "Total consolidado"
    assert_checked_field "tiendas-todas"

    uncheck "tiendas-todas"
    assert_no_checked_field "tienda_ids_#{tiendas(:centro).id}"
    assert_no_checked_field "tienda_ids_#{tiendas(:norte).id}"

    check "tienda_ids_#{tiendas(:norte).id}"
    assert_no_checked_field "tiendas-todas"
    click_on "Ver reporte"

    assert_selector "#total-facturas", text: "L 300.00"
    assert_no_selector "#ventas-por-tienda"
    assert_checked_field "tienda_ids_#{tiendas(:norte).id}"
    assert_no_checked_field "tienda_ids_#{tiendas(:centro).id}"

    check "tienda_ids_#{tiendas(:centro).id}"
    assert_checked_field "tiendas-todas"
    assert_empty errores_de_consola_del_navegador
  end
end
