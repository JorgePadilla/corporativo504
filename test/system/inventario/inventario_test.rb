require "application_system_test_case"

class Inventario::InventarioTest < ApplicationSystemTestCase
  test "el bodeguero crea un producto, registra la compra, lo traslada y lo ve en el kardex" do
    iniciar_sesion(usuarios(:bodeguero))
    within("nav[aria-label=Principal]") { click_on "Inventario" }
    assert_selector "h1", text: "Productos"

    click_on "+ Nuevo producto"
    fill_in "Código", with: "CAF-400"
    fill_in "Nombre", with: "Café molido 400 g"
    fill_in "Categoría", with: "Abarrotes"
    fill_in "Precio con ISV (L)", with: "115.00"
    select "15 %", from: "Impuesto"
    fill_in "Stock mínimo", with: "12"
    click_on "Guardar producto"
    assert_text "Producto Café molido 400 g creado."

    within("#menu-inventario") { click_on "Compras" }
    assert_text "Aún no hay compras"
    click_on "+ Registrar compra", match: :first
    select "Bodega Centro · Tienda Centro", from: "Bodega"
    fill_in "Proveedor", with: "Distribuidora La Económica"
    within("#linea-1") do
      select "Café molido 400 g · CAF-400 (UND)", from: "Producto"
      fill_in "Cantidad", with: "24"
      fill_in "Costo unitario (L)", with: "88.00"
    end
    click_on "Registrar compra"
    assert_text "Compra registrada: 1 línea por L 2,112.00 en Bodega Centro."
    click_on "Café molido 400 g" # el kardex del producto en esa bodega
    assert_selector "#saldo-final", text: "24 UND"
    assert_text "Costo promedio"
    assert_text "L 88.00"

    click_on "Traslado entre bodegas"
    select "Bodega Norte · Tienda Norte", from: "Bodega de destino"
    fill_in "Cantidad", with: "4"
    click_on "Registrar traslado"
    assert_text "4 UND de Café molido 400 g de Bodega Centro a Bodega Norte."
    within("#kardex") do
      assert_text "Traslado (salida)"
      assert_text "Traslado (entrada)"
    end
    assert_selector "#saldo-final", text: "24 UND" # todas las bodegas

    within("#menu-inventario") { click_on "Existencias" }
    fill_in "Buscar", with: "café"
    within("#existencias") do
      assert_text "Café molido 400 g"
      assert_no_text "Arroz Progreso"
      assert_text "20 UND"
      assert_text "4 UND"
    end
    assert_current_path(/q=caf/)

    check "Solo bajo mínimo"
    within("#existencias") { assert_text "No hay productos con ese filtro." }
  end

  test "el cajero ve el catálogo con precios y sin costos ni movimientos" do
    iniciar_sesion(usuarios(:cajero))
    within("nav[aria-label=Principal]") { click_on "Inventario" }

    assert_selector "h1", text: "Productos"
    within("#productos") do
      assert_text "Arroz Progreso 1 lb"
      assert_text "L 21.50"
      assert_no_text "Costo"
      assert_no_link "Kardex"
    end
    within("#menu-inventario") do
      assert_no_link "Existencias"
      assert_no_link "Compras"
      assert_no_link "Ajustes"
    end
  end
end
