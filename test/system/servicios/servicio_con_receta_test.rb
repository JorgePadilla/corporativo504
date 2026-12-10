require "application_system_test_case"

# Clínica dental de punta a punta: el admin crea "Limpieza dental" como servicio con su receta (2 pares de guantes y
# 1 brocha), la cajera la factura en la caja y las existencias de los insumos bajan.
class ServiciosServicioConRecetaTest < ApplicationSystemTestCase
  include ServiciosPruebasHelper
  include PosConsolaLimpia

  setup do
    @guantes = insumo!("GUANTE-M", "Guantes de nitrilo (par)", costo: 450)
    @brocha = insumo!("BROCHA-01", "Brocha de profilaxis", costo: 1_200)
    entrada!(@guantes, 10_000)
    entrada!(@brocha, 5_000)
    # El demo está activo por defecto: se apaga explícitamente (sin tocar los demás módulos) para que el cobro
    # siga sin el modal y el módulo inventario siga mostrando existencias.
    sin_tenant { tiendas(:centro).update_columns(modulos: tiendas(:centro).modulos.merge("demo" => false)) }
  end

  def filas = all("[data-fila-receta]")

  test "el admin crea el servicio con receta, la cajera lo factura y bajan los insumos" do
    iniciar_sesion(usuarios(:admin))
    visit new_inventario_producto_path
    fill_in "Código", with: "LIMP-01"
    fill_in "Nombre", with: "Limpieza dental"
    fill_in "Precio con ISV (L)", with: "800.00"
    select "Exento", from: "Impuesto"
    assert_field "Stock mínimo"
    check "Es un servicio (no lleva inventario)"
    assert_no_field "Stock mínimo" # un servicio no lleva inventario
    click_on "Guardar producto"
    assert_text "Producto Limpieza dental creado."

    within("#productos") do
      assert_text "Servicio"
      click_on "Receta de Limpieza dental"
    end
    assert_selector "h1", text: "Receta de Limpieza dental"

    within(filas.first) do
      fill_in "Insumo", with: "GUANTE-M"
      fill_in "Cantidad por servicio", with: "2"
    end
    click_on "+ Agregar insumo"
    assert_selector "[data-fila-receta]", count: 2
    within(filas.last) do
      fill_in "Insumo", with: "BROCHA-01"
      fill_in "Cantidad por servicio", with: "1"
    end
    click_on "Guardar receta"
    assert_text "Receta de Limpieza dental guardada: 2 insumos."
    assert_selector "[data-fila-receta]", text: "Guantes de nitrilo (par)"
    assert_selector "[data-fila-receta]", text: "Brocha de profilaxis"
    cerrar_sesion

    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(cajas(:caja1))
    fill_in "Buscar producto o escanear código", with: "Limpieza"
    tarjeta = find("button[aria-label='Agregar Limpieza dental']")
    assert_includes tarjeta.text, "Servicio"
    tarjeta.click
    assert_selector "#pos-lineas [data-linea]", text: "Limpieza dental"
    click_on "COBRAR L 800.00"
    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_no_selector "#aviso-stock"

    factura = sin_tenant { Factura.sole }
    assert_equal 80_000, factura.total_centavos
    assert_equal 8_000, stock_de(@guantes)
    assert_equal 4_000, stock_de(@brocha)
    assert_equal %w[consumo consumo], movimientos_de(factura.numero).map(&:tipo)
    click_on "Nueva venta"
    assert_no_selector "#venta-lista"
    cerrar_sesion

    iniciar_sesion(usuarios(:admin))
    visit inventario_existencias_path(q: "BROCHA")
    within("#existencias") { assert_text "4 UND" }
  end
end
