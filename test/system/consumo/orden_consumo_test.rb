require "application_system_test_case"

# La asistente de la clínica (rol bodeguero) ingresa una vez los insumos que se gastaron y el sistema los rebaja todos.
class ConsumoOrdenConsumoSistemaTest < ApplicationSystemTestCase
  include InventarioPruebasHelper

  setup do
    @guantes, @mascarillas, @resina = con_tenant(empresas(:principal)) do
      [ Producto.create!(codigo: "GUA-M", nombre: "Guantes de nitrilo talla M", unidad: "UND", precio_centavos: 0,
                         costo_centavos: 0, tipo_isv: "exento", stock_minimo_milesimas: 50_000),
        Producto.create!(codigo: "MAS-3C", nombre: "Mascarilla quirúrgica 3 capas", unidad: "UND", precio_centavos: 0,
                         costo_centavos: 0, tipo_isv: "exento", stock_minimo_milesimas: 20_000),
        Producto.create!(codigo: "RES-A2", nombre: "Resina compuesta A2 (g)", unidad: "LB", precio_centavos: 0,
                         costo_centavos: 0, tipo_isv: "exento") ]
    end
    kardex!(bodegas(:centro), @guantes, :compra, 100_000, costo_unit_centavos: 350)    # L 3.50 c/u
    kardex!(bodegas(:centro), @mascarillas, :compra, 60_000, costo_unit_centavos: 200) # L 2.00 c/u
    kardex!(bodegas(:centro), @resina, :compra, 4_000, costo_unit_centavos: 90_000)   # L 900.00 la libra
  end

  def fila(numero) = all("#lineas [data-inventario--lineas-target=lista] [data-inventario--lineas-target=fila]")[numero - 1]

  test "la asistente crea una orden de 3 líneas, ve el aviso de stock, la orden en el listado y en el detalle, y el consumo en el kardex" do
    iniciar_sesion(usuarios(:bodeguero))
    within("nav[aria-label=Principal]") { click_on "Inventario" }
    within("#menu-inventario") { click_on "Consumo interno" }
    assert_selector "h1", text: "Consumo interno"
    assert_text "No hay órdenes de consumo"
    click_on "+ Nueva orden", match: :first

    assert_selector "h1", text: "Orden de consumo"
    select "Bodega Centro · Tienda Centro", from: "Bodega"
    fill_in "Motivo", with: "Limpiezas de la semana"

    within(fila(1)) do
      select "Guantes de nitrilo talla M · GUA-M (UND)", from: "Producto"
      fill_in "Cantidad", with: "60"
    end
    click_on "+ Agregar línea"
    assert_selector "#lineas [data-inventario--lineas-target=fila]", count: 2
    within(fila(2)) do
      select "Mascarilla quirúrgica 3 capas · MAS-3C (UND)", from: "Producto"
      fill_in "Cantidad", with: "10"
    end
    click_on "+ Agregar línea"
    within(fila(3)) do
      select "Resina compuesta A2 (g) · RES-A2 (LB)", from: "Producto"
      fill_in "Cantidad", with: "0.5"
    end
    click_on "Registrar consumo"

    assert_text "Orden de consumo OC-000001 registrada en Bodega Centro: 3 productos rebajados."
    within("#aviso") do
      assert_text "Revise el stock"
      assert_text "Guantes de nitrilo talla M (40 UND, bajo el mínimo)"
      assert_no_text "Mascarilla"
    end
    assert_selector "h1", text: "Orden de consumo OC-000001"
    within("#lineas-orden") do
      assert_selector "tbody tr", count: 3
      assert_text "Guantes de nitrilo talla M"
      assert_text "60 UND"
      assert_text "0.5 LB"
      assert_text "Bajo mínimo"
    end
    # 60 × 3.50 + 10 × 2.00 + 0.5 × 900.00 = 210 + 20 + 450
    assert_selector "#costo-total", text: "L 680.00"
    # El botón llama a window.print() (Stimulus inventario--imprimir-consumo); aquí se cambia por una marca.
    page.execute_script("window.print = () => { document.body.dataset.impreso = 'si' }")
    click_on "Imprimir"
    assert_selector "body[data-impreso=si]"

    click_on "Ver órdenes"
    within("#ordenes-consumo") do
      assert_text "OC-000001"
      assert_text "Bodega Centro"
      assert_text usuarios(:bodeguero).nombre
      assert_text "L 680.00"
      assert_text "Limpiezas de la semana"
      click_on "OC-000001"
    end

    within("#lineas-orden") { click_on "Guantes de nitrilo talla M" }
    assert_selector "h1", text: "Kardex · Guantes de nitrilo talla M"
    within("#kardex") do
      assert_text "Consumo interno"
      assert_link "OC-000001"
      assert_text "Limpiezas de la semana"
    end
    assert_selector "#saldo-final", text: "40 UND"
    assert_empty errores_de_consola_del_navegador
  end

  test "con un error, las filas agregadas se conservan con el error junto a su fila" do
    iniciar_sesion(usuarios(:bodeguero))
    visit new_inventario_consumo_path
    select "Bodega Centro · Tienda Centro", from: "Bodega"
    fill_in "Motivo", with: "Turno de la tarde"
    within(fila(1)) do
      select "Guantes de nitrilo talla M · GUA-M (UND)", from: "Producto"
      fill_in "Cantidad", with: "2"
    end
    click_on "+ Agregar línea"
    within(fila(2)) do
      select "Mascarilla quirúrgica 3 capas · MAS-3C (UND)", from: "Producto"
      fill_in "Cantidad", with: "1.5"
    end
    click_on "Registrar consumo"

    assert_selector "#errores", text: "Revise las líneas marcadas"
    assert_selector "#lineas [data-inventario--lineas-target=fila]", count: 2
    within(fila(1)) { assert_no_selector "[data-error]" }
    within(fila(2)) { assert_selector "[data-error=cantidad]", text: "debe ser un número entero" }
    assert_equal 0, sin_tenant { OrdenConsumo.count }

    within(fila(2)) { fill_in "Cantidad", with: "1" }
    click_on "Registrar consumo"
    assert_text "Orden de consumo OC-000001 registrada"
    assert_equal 98_000, existencia(bodegas(:centro), @guantes)
  end
end
