require "application_system_test_case"

# Filtro de tiendas del cierre (frente reporte-tiendas): la lista Todas / cada tienda filtra el reporte.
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

  test "la lista de tiendas filtra el cierre y vuelve a Todas" do
    iniciar_sesion(usuarios(:admin))
    visit reportes_cierre_path

    assert_selector "#total-facturas", text: "L 343.00"
    assert_selector "#ventas-por-tienda", text: "Total consolidado"
    assert_select "tienda_id", selected: "Todas las tiendas"

    select "Tienda Norte · 001", from: "tienda_id"
    click_on "Ver reporte"
    assert_selector "#total-facturas", text: "L 300.00"
    assert_no_selector "#ventas-por-tienda"
    assert_select "tienda_id", selected: "Tienda Norte · 001"

    select "Todas las tiendas", from: "tienda_id"
    click_on "Ver reporte"
    assert_selector "#total-facturas", text: "L 343.00"
    assert_empty errores_de_consola_del_navegador
  end

  test "en el panel la lista de tiendas cambia las cifras al escoger" do
    iniciar_sesion(usuarios(:admin))
    visit root_path

    assert_selector "#tabla-por-tienda", text: "Tienda Norte"
    select "Tienda Norte · 001", from: "tienda_id"
    assert_no_selector "#ventas-por-tienda"
    assert_selector "#kpi-ventas-hoy", text: "L 300.00"
    assert_empty errores_de_consola_del_navegador
  end
end
