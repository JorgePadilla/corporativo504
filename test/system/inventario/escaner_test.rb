require "application_system_test_case"

# Escaneo continuo (prospecto llantera): la pistola teclea el código y manda Enter.
class EscanerSistemaTest < ApplicationSystemTestCase
  test "compra: 3 lecturas del mismo código dejan una fila con 3 y el costo promedio; otro código usa la fila siguiente" do
    iniciar_sesion(usuarios(:bodeguero))
    visit new_inventario_compra_path
    fill_in "Proveedor", with: "Llantas del Norte"
    select "Bodega Centro · Tienda Centro", from: "Bodega"

    3.times { escanear "7421000000017" }
    assert_selector "#mensaje-escaner", text: "Arroz Progreso 1 lb: 3 UND"
    within("#linea-1") do
      assert_select "Producto", selected: "Arroz Progreso 1 lb · 7421000000017 (UND)"
      assert_field "Cantidad", with: "3"
      assert_field "Costo unitario (L)", with: "17.00"
    end

    escanear "FRIJOL-LB"
    within("#linea-2") do
      assert_select "Producto", selected: "Frijol rojo (libra) · FRIJOL-LB (LB)"
      assert_field "Cantidad", with: "1"
    end

    # Con las filas llenas, una lectura nueva agrega otra fila
    within("#linea-3") { select "Cerveza Salva Vida 355 ml · 7421000000024 (UND)", from: "Producto" }
    within("#linea-3") { fill_in "Cantidad", with: "2"; fill_in "Costo unitario (L)", with: "22.00" }
    escanear "7421000000024"
    within("#linea-3") { assert_field "Cantidad", with: "3" }
    escanear "7421000000017"
    within("#linea-1") { assert_field "Cantidad", with: "4" }
    assert_selector "#lineas-compra .fila-compra", count: 3

    click_on "Registrar compra"
    assert_text "Compra registrada: 3 líneas"
    assert_empty errores_de_consola_del_navegador
  end

  test "código desconocido: avisa y ofrece crearlo; el Enter de la pistola no envía el formulario" do
    iniciar_sesion(usuarios(:bodeguero))
    visit new_inventario_compra_path
    escanear "LL2055516MI"
    assert_selector "#mensaje-escaner", text: "No hay un producto con el código LL2055516MI."
    assert_link "Crear producto con este código", href: new_inventario_producto_path(codigo: "LL2055516MI")
    assert_selector "h1", text: "Registrar compra"
    assert_no_text "Revise lo siguiente"
  end

  test "un catálogo grande: el producto escaneado se agrega aunque no esté en la lista recortada" do
    con_tenant(empresas(:principal)) do
      Producto.insert_all(Array.new(Inventario::InventarioHelper::LIMITE_OPCIONES_PRODUCTOS + 5) do |i|
        { empresa_id: empresas(:principal).id, codigo: format("A%05d", i), nombre: format("Aaa producto %05d", i), precio_centavos: 100 }
      end)
      Producto.create!(codigo: "ZZLLANTA1", nombre: "Zz Llanta 265/70R16", precio_centavos: 400_000, costo_centavos: 300_000)
    end
    iniciar_sesion(usuarios(:bodeguero))
    visit new_inventario_compra_path
    escanear "ZZLLANTA1"
    within("#linea-1") do
      assert_select "Producto", selected: "Zz Llanta 265/70R16 · ZZLLANTA1 (UND)"
      assert_field "Costo unitario (L)", with: "3000.00"
    end
  end

  test "ajuste de salida: dos lecturas dejan cantidad 2 y se registra" do
    iniciar_sesion(usuarios(:bodeguero))
    visit new_inventario_ajuste_path
    assert_equal "escanear", page.evaluate_script("document.activeElement.id")
    escanear "7421000000017"
    escanear "7421000000017"
    assert_select "Producto", selected: "Arroz Progreso 1 lb · 7421000000017 (UND)"
    assert_field "Cantidad", with: "2"
    escanear "7421000000024"
    assert_select "Producto", selected: "Cerveza Salva Vida 355 ml · 7421000000024 (UND)"
    assert_field "Cantidad", with: "1"
    escanear "7421000000024"

    select "Bodega Centro · Tienda Centro", from: "Bodega"
    choose "Restar (merma, daño, faltante)"
    fill_in "Motivo", with: "Llanta dañada"
    click_on "Registrar ajuste"
    assert_text "Ajuste registrado"
    movimiento = sin_tenant { MovimientoInventario.order(:id).last }
    assert_equal [ productos(:cerveza).id, -2_000 ], [ movimiento.producto_id, movimiento.cantidad_milesimas ]
  end

  test "orden de consumo: cada lectura suma a la línea del insumo" do
    iniciar_sesion(usuarios(:bodeguero))
    visit new_inventario_consumo_path
    2.times { escanear "7421000000024" }
    escanear "7421000000017"
    within(all("#lineas [data-inventario--lineas-target=fila]")[0]) { assert_field "Cantidad", with: "2" }
    within(all("#lineas [data-inventario--lineas-target=fila]")[1]) { assert_field "Cantidad", with: "1" }
  end

  private
    # La pistola teclea rápido y manda Enter al campo que tiene el foco.
    def escanear(codigo)
      find_field("Escanear").send_keys(codigo, :enter)
      assert_field "Escanear", with: ""
      assert_selector "#mensaje-escaner:not(:empty)"
    end
end
