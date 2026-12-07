require "test_helper"

# Un supervisor limitado a Tienda Centro solo ve esa tienda (Current.tiendas_permitidas), pero el encabezado del
# reporte en pantalla y en Excel dice "Todas las tiendas" (el PDF sí dice "Tienda Centro": encabezado_pdf usa
# tiendas_disponibles.one?). El dueño que recibe ese Excel cree que es el total de la empresa.
class QaProductoReporteTiendaLimitadaTest < ActionDispatch::IntegrationTest
  test "el cierre en pantalla del supervisor de una tienda nombra su tienda" do
    iniciar_sesion(usuarios(:supervisor))

    get reportes_cierre_path
    assert_response :success
    assert_no_match "Todas las tiendas", response.body
    assert_select "header p, h1 ~ p", text: /Tienda Centro/
  end

  test "el Excel del cierre del supervisor de una tienda nombra su tienda" do
    iniciar_sesion(usuarios(:supervisor))

    get reportes_cierre_path(format: :xlsx)
    assert_response :success
    textos = +""
    Zip::File.open_buffer(response.body.b) do |zip|
      zip.glob("xl/**/*.xml").each { |entrada| textos << entrada.get_input_stream.read.force_encoding("UTF-8") }
    end
    assert_match "Cierre diario", textos # el Excel sí se leyó
    assert_no_match "Todas las tiendas", textos
  end
end
