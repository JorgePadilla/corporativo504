require "application_system_test_case"

# La gráfica de ApexCharts del panel se dibuja (solo con ver_ventas) y los reportes cargan sin errores de JavaScript.
class Reportes::PanelYReportesTest < ApplicationSystemTestCase
  setup do
    crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ])
  end

  test "el admin ve la gráfica de ventas de 7 días dibujada con ApexCharts" do
    iniciar_sesion(usuarios(:admin))

    assert_selector "#kpi-ventas-hoy", text: "L 43.00"
    within "#grafica-ventas" do
      assert_selector "svg.apexcharts-svg"
      assert_selector ".apexcharts-bar-area", count: 7, visible: :all
    end
    assert_empty errores_de_consola
  end

  test "el cajero no ve la gráfica ni cifras de ventas" do
    iniciar_sesion(usuarios(:cajero))

    assert_selector "#mi-caja", text: "Caja 1"
    assert_no_selector "#grafica-ventas"
    assert_no_text "L 43.00"
  end

  test "el cierre se filtra por periodo y el SAR muestra sus tres exportaciones" do
    iniciar_sesion(usuarios(:admin))
    click_on "Reportes"

    assert_selector "h1", text: "Cierre diario"
    assert_selector "#total-facturas", text: "L 43.00"
    select "Mensual", from: "Periodo"
    click_on "Ver reporte"
    assert_selector "h1", text: "Cierre mensual"
    assert_selector "#total-facturas", text: "L 43.00"

    within("#pestanas-reportes") { click_on "SAR" }
    assert_selector "#sar-art53", text: "1 documento"
    assert_selector "#sar-art42"
    assert_selector "#sar-art38", text: "L 43.00"
    assert_empty errores_de_consola
  end

  private
    def errores_de_consola
      page.driver.browser.logs.get(:browser).select { |entrada| entrada.level == "SEVERE" }.map(&:message)
    end
end
