require "application_system_test_case"

# La asistente de la clínica registra la factura del proveedor completa, con la foto adjunta.
class ComprasSistemaTest < ApplicationSystemTestCase
  test "el bodeguero registra una compra de 3 líneas con foto, la ve en el listado, abre el detalle y la foto carga" do
    iniciar_sesion(usuarios(:bodeguero))
    within("nav[aria-label=Principal]") { click_on "Inventario" }
    within("#menu-inventario") { click_on "Compras" }
    assert_selector "h1", text: "Compras"
    assert_text "Aún no hay compras"
    click_on "+ Registrar compra", match: :first

    assert_selector "h1", text: "Registrar compra"
    fill_in "Proveedor", with: "Dental Depot Honduras"
    fill_in "Número de factura del proveedor", with: "000-001-01-00004567"
    select "Bodega Centro · Tienda Centro", from: "Bodega"
    attach_file "Foto de la factura", Rails.root.join("test/fixtures/files/compras/factura.png")

    llenar_linea("#linea-1", "Arroz Progreso 1 lb · 7421000000017 (UND)", "10", "18.00")
    llenar_linea("#linea-2", "Cerveza Salva Vida 355 ml · 7421000000024 (UND)", "2", "22.50")
    llenar_linea("#linea-3", "Frijol rojo (libra) · FRIJOL-LB (LB)", "3.5", "20.10")

    # Agregar y quitar una fila (Stimulus inventario--lineas)
    click_on "+ Agregar línea"
    assert_selector "#lineas-compra .fila-compra", count: 4
    within(all("#lineas-compra .fila-compra").last) { click_on "Quitar" }
    assert_selector "#lineas-compra .fila-compra", count: 3

    click_on "Registrar compra"
    assert_text "Compra registrada: 3 líneas por L 295.35 en Bodega Centro."
    assert_selector "h1", text: "Compra a Dental Depot Honduras"
    within("#lineas-compra") do
      assert_selector "tbody tr", count: 3
      assert_text "3.5 LB"
      assert_text "L 70.35"
    end
    assert_selector "#total-compra", text: "L 295.35"
    assert_operator ancho_de_la_foto, :>, 0, "la foto de la factura no cargó"

    click_on "Ver compras"
    within("#compras") do
      assert_text "Dental Depot Honduras"
      assert_text "000-001-01-00004567"
      assert_text "Bodega Centro"
      assert_text "L 295.35"
      assert_selector "[data-foto]", count: 1
      click_on "Dental Depot Honduras"
    end
    assert_selector "h1", text: "Compra a Dental Depot Honduras"
    assert_operator ancho_de_la_foto, :>, 0
    assert_empty errores_de_consola_del_navegador
  end

  test "con un error se conservan las filas y el error aparece junto a su fila" do
    iniciar_sesion(usuarios(:bodeguero))
    visit new_inventario_compra_path
    fill_in "Proveedor", with: "Dental Depot"
    select "Bodega Centro · Tienda Centro", from: "Bodega"
    llenar_linea("#linea-1", "Arroz Progreso 1 lb · 7421000000017 (UND)", "10", "18.00")
    llenar_linea("#linea-2", "Cerveza Salva Vida 355 ml · 7421000000024 (UND)", "1.5", "22.00")
    click_on "Registrar compra"

    assert_selector "#errores", text: "Línea 2: Cantidad debe ser un número entero"
    within("#linea-2") { assert_text "Cantidad debe ser un número entero" }
    within("#linea-1") { assert_field "Cantidad", with: "10" }
    within("#linea-2") { fill_in "Cantidad", with: "2" }
    click_on "Registrar compra"
    assert_text "Compra registrada: 2 líneas por L 224.00 en Bodega Centro."
  end

  private
    def llenar_linea(fila, producto, cantidad, costo)
      within(fila) do
        select producto, from: "Producto"
        fill_in "Cantidad", with: cantidad
        fill_in "Costo unitario (L)", with: costo
      end
    end

    # Ancho real de la imagen ya decodificada (0 si no cargó).
    def ancho_de_la_foto
      assert_selector "img#imagen-factura"
      page.evaluate_async_script(<<~JS)
        const listo = arguments[arguments.length - 1]
        const imagen = document.getElementById("imagen-factura")
        imagen.decode().then(() => listo(imagen.naturalWidth)).catch(() => listo(0))
      JS
    end
end
