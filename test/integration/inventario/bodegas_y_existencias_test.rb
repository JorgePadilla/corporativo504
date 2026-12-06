require "test_helper"

class Inventario::BodegasYExistenciasTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper

  test "el admin crea, renombra y desactiva una bodega" do
    iniciar_sesion(usuarios(:admin))

    post inventario_bodegas_path, params: { bodega: { nombre: "  Sala de ventas ", tienda_id: tiendas(:norte).id, activa: "1" } }
    assert_redirected_to inventario_bodegas_path
    bodega = sin_tenant { Bodega.find_by!(nombre: "Sala de ventas") }
    assert_equal [ empresas(:principal).id, tiendas(:norte).id ], [ bodega.empresa_id, bodega.tienda_id ]

    patch inventario_bodega_path(bodega), params: { bodega: { nombre: "Sala", activa: "0" } }
    assert_redirected_to inventario_bodegas_path
    assert_equal [ "Sala", false ], [ bodega.reload.nombre, bodega.activa ]

    follow_redirect!
    assert_select "#bodegas", text: /Sala.*Inactiva/m
  end

  test "una bodega sin nombre o sin tienda no se guarda" do
    iniciar_sesion(usuarios(:admin))
    post inventario_bodegas_path, params: { bodega: { nombre: "", tienda_id: "" } }

    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Nombre no puede estar en blanco/
    assert_select "#errores li", text: /Tienda/
  end

  test "existencias por bodega con filtro bajo mínimo (sin fila de existencia cuenta como 0)" do
    # arroz: mínimo 10, frijol: mínimo 20 (LB), cerveza: mínimo 0
    kardex!(bodegas(:centro), productos(:arroz), :compra, 25_000, costo_unit_centavos: 1_700)
    kardex!(bodegas(:norte), productos(:arroz), :compra, 4_000, costo_unit_centavos: 1_700)
    kardex!(bodegas(:centro), productos(:frijol), :compra, 15_500, costo_unit_centavos: 2_000)
    kardex!(bodegas(:centro), productos(:cerveza), :compra, 24_000, costo_unit_centavos: 2_200)
    kardex!(bodegas(:centro), productos(:cerveza), :venta, -24_000)
    iniciar_sesion(usuarios(:bodeguero))

    get inventario_existencias_path(bodega_id: bodegas(:centro).id)
    assert_select "#existencias tbody tr", 3
    assert_select "#existencias", text: /25 UND/
    assert_select "#existencias", text: /15\.5 LB/

    get inventario_existencias_path(bodega_id: bodegas(:centro).id, bajo_minimo: "1")
    assert_select "#existencias tbody tr", 2
    assert_select "#existencias", text: /Frijol rojo.*Bajo mínimo/m
    assert_select "#existencias", text: /Cerveza.*Agotado/m
    assert_select "#existencias", text: /Arroz/, count: 0

    # Norte: el arroz tiene 4 (< 10) y los demás nunca entraron (0)
    get inventario_existencias_path(bodega_id: bodegas(:norte).id, bajo_minimo: "1")
    assert_select "#existencias tbody tr", 3

    # Todas: columnas por bodega y total
    get inventario_existencias_path(q: "Arroz")
    assert_select "#existencias th", text: "Bodega Centro"
    assert_select "#existencias th", text: "Bodega Norte"
    assert_select "#existencias td", text: "29 UND"
    # 29 × 17.00 + 15.5 × 20.00 = 493 + 310 = L 803.00
    assert_select "#valor-inventario", text: /L 803\.00/
  end

  test "el supervisor de la Tienda Centro solo ve la bodega de su tienda" do
    iniciar_sesion(usuarios(:supervisor))
    get inventario_existencias_path

    assert_select "#pestanas-bodega a", text: "Bodega Centro"
    assert_select "#pestanas-bodega a", text: "Bodega Norte", count: 0
    assert_select "#existencias th", text: "Bodega Norte", count: 0
  end

  test "el kardex muestra entradas, salidas y saldo dentro de las fechas" do
    arroz = productos(:arroz)
    travel_to Time.zone.local(2026, 11, 2, 10) do
      kardex!(bodegas(:centro), arroz, :compra, 10_000, costo_unit_centavos: 1_700, proveedor: "Antes del periodo")
    end
    travel_to Time.zone.local(2026, 12, 1, 9) do
      kardex!(bodegas(:centro), arroz, :venta, -1_500, referencia: "000-001-01-00000010")
      kardex!(bodegas(:centro), arroz, :ajuste, -500, nota: "Bolsa rota", usuario: usuarios(:bodeguero))
    end
    iniciar_sesion(usuarios(:supervisor))

    get inventario_producto_kardex_path(arroz, desde: "2026-11-20", hasta: "2026-12-05")
    assert_response :success
    assert_select "#saldo-inicial", "10 UND"
    assert_select "#kardex tbody tr", 3 # saldo inicial + 2 movimientos
    assert_select "#kardex", text: /000-001-01-00000010/
    assert_select "#kardex", text: /Bolsa rota · Bruno Bodeguero/
    assert_select "#saldo-final", "8 UND"
    assert_select "#kardex", text: /Antes del periodo/, count: 0

    get inventario_producto_kardex_path(arroz, desde: "no-es-fecha")
    assert_response :success
  end

  test "no se desactiva una bodega que usa una caja activa ni una que tiene existencias" do
    kardex!(bodegas(:centro), productos(:arroz), :compra, 10_000, costo_unit_centavos: 1_700)
    iniciar_sesion(usuarios(:admin))

    patch inventario_bodega_path(bodegas(:centro)), params: { bodega: { activa: "0" } }
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /la usa una caja activa \(Caja 1, Caja 2\)/
    assert_select "#errores li", text: /tiene existencias/
    assert bodegas(:centro).reload.activa?

    # Se puede renombrar sin desactivarla
    patch inventario_bodega_path(bodegas(:centro)), params: { bodega: { nombre: "Bodega Central" } }
    assert_redirected_to inventario_bodegas_path
  end

  test "una bodega sin cajas activas y en cero sí se desactiva" do
    sin_tenant { Caja.where(bodega: bodegas(:norte)).update_all(activa: false) }
    kardex!(bodegas(:norte), productos(:arroz), :compra, 2_000, costo_unit_centavos: 1_700)
    kardex!(bodegas(:norte), productos(:arroz), :ajuste, -2_000, nota: "Traslado manual")
    iniciar_sesion(usuarios(:admin))

    patch inventario_bodega_path(bodegas(:norte)), params: { bodega: { activa: "0" } }
    assert_redirected_to inventario_bodegas_path
    assert_not bodegas(:norte).reload.activa?

    # Ya inactiva, se puede renombrar
    patch inventario_bodega_path(bodegas(:norte)), params: { bodega: { nombre: "Norte vieja" } }
    assert_redirected_to inventario_bodegas_path
  end

  test "el listado de bodegas calcula el valor de todas en una sola consulta" do
    sin_tenant { 5.times { |i| Bodega.create!(empresa: empresas(:principal), tienda: tiendas(:centro), nombre: "Extra #{i}") } }
    kardex!(bodegas(:centro), productos(:arroz), :compra, 4_000, costo_unit_centavos: 1_750)
    iniciar_sesion(usuarios(:admin))

    assert_equal 1, consultas_de_valor { get inventario_bodegas_path }
    assert_response :success
    assert_select "#bodegas", text: /L 70\.00/ # 4 × L 17.50
    assert_select "#bodegas", text: /L 0\.00/  # bodegas sin existencias
  end

  private
    def consultas_de_valor(&bloque)
      sumas = 0
      contar = ->(*, datos) { sumas += 1 if datos[:sql].include?("productos.costo_centavos") }
      ActiveSupport::Notifications.subscribed(contar, "sql.active_record", &bloque)
      sumas
    end
end

