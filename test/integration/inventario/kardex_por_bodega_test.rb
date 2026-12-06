require "test_helper"

# Criterio de docs/PLAN.md: "Inventario: Venta, compra, traslado, ajuste, anulación y devolución →
# Existencias = suma del kardex por bodega".
# Compra, traslado y ajuste entran por las pantallas del inventario; venta, anulación y devolución las registran
# pos y fiscal con Inventario::Kardex.registrar! (aquí se simulan llamándolo igual que ellos).
# Por eso el criterio sigue "pendiente" en test/criterios.yml: al integrar pos y fiscal, la venta, la anulación y
# la devolución de esta prueba deben pasar por sus rutas reales (cobro en el POS, anulación y nota de crédito).
class Inventario::KardexPorBodegaTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper

  setup do
    @centro = bodegas(:centro)
    @norte = bodegas(:norte)
    @arroz = productos(:arroz)
    @frijol = productos(:frijol)
    iniciar_sesion(usuarios(:bodeguero))
  end

  test "venta, compra, traslado, ajuste, anulación y devolución: existencias = suma del kardex en cada bodega" do
    # Compras (pantalla)
    compra(@centro, @arroz, "24", "17.00")
    compra(@centro, @frijol, "50.5", "20.00")
    compra(@norte, @arroz, "6", "18.00")

    # Venta y su anulación, devolución (pos y fiscal)
    kardex!(@centro, @arroz, :venta, -3_000, referencia: "000-001-01-00000001")
    kardex!(@centro, @frijol, :venta, -2_250, referencia: "000-001-01-00000002")
    kardex!(@centro, @arroz, :anulacion, 3_000, referencia: "000-001-01-00000001")
    kardex!(@centro, @arroz, :venta, -2_000, referencia: "000-001-01-00000003")
    kardex!(@centro, @arroz, :devolucion, 1_000, referencia: "000-001-06-00000001")

    # Traslados (pantalla): par salida/entrada
    traslado(@centro, @norte, @arroz, "5")
    traslado(@centro, @norte, @frijol, "10.25")
    traslado(@norte, @centro, @arroz, "1")

    # Ajustes (pantalla)
    ajuste(@centro, @frijol, "restar", "0.5", "Bolsa rota")
    ajuste(@norte, @arroz, "sumar", "2", "Conteo físico")

    tipos = sin_tenant { MovimientoInventario.distinct.pluck(:tipo) }
    assert_equal %w[ajuste anulacion compra devolucion traslado_entrada traslado_salida venta], tipos.sort

    [ @centro, @norte ].product([ @arroz, @frijol ]).each do |bodega, producto|
      assert_equal suma_kardex(bodega, producto), existencia(bodega, producto),
                   "#{bodega.nombre} / #{producto.nombre}: existencia distinta de la suma del kardex"
    end

    # Cifras a mano: centro arroz 24 - 3 + 3 - 2 + 1 - 5 + 1 = 19; norte arroz 6 + 5 - 1 + 2 = 12
    assert_equal 19_000, existencia(@centro, @arroz)
    assert_equal 12_000, existencia(@norte, @arroz)
    # frijol: centro 50.5 - 2.25 - 10.25 - 0.5 = 37.5; norte 10.25
    assert_equal 37_500, existencia(@centro, @frijol)
    assert_equal 10_250, existencia(@norte, @frijol)

    # La pantalla de existencias muestra lo mismo que el kardex
    get inventario_existencias_path(bodega_id: @centro.id, q: "Arroz")
    assert_select "#existencias td", text: "19 UND"
    get inventario_producto_kardex_path(@arroz, bodega_id: @norte.id)
    assert_select "#saldo-final", text: "12 UND"
  end

  test "el traslado registra el par salida/entrada con la misma referencia y en una sola operación" do
    compra(@centro, @arroz, "10", "17.00")
    traslado(@centro, @norte, @arroz, "4")

    salida, entrada = sin_tenant do
      MovimientoInventario.where(producto: @arroz).where(tipo: %w[traslado_salida traslado_entrada]).order(:id).to_a
    end
    assert_equal [ "traslado_salida", -4_000, @centro.id ], [ salida.tipo, salida.cantidad_milesimas, salida.bodega_id ]
    assert_equal [ "traslado_entrada", 4_000, @norte.id ], [ entrada.tipo, entrada.cantidad_milesimas, entrada.bodega_id ]
    assert_equal salida.referencia, entrada.referencia
    assert_match(/\ATR-\d{8}-[A-Z0-9]{5}\z/, salida.referencia)
    assert_equal usuarios(:bodeguero).id, salida.usuario_id
  end

  test "no se traslada más de lo que hay en la bodega de origen" do
    compra(@centro, @arroz, "3", "17.00")

    assert_no_difference -> { sin_tenant { MovimientoInventario.count } } do
      post inventario_traslados_path, params: { inventario_traslado: { bodega_origen_id: @centro.id, bodega_destino_id: @norte.id,
                                                                       producto_id: @arroz.id, cantidad: "3.5" } }
    end
    assert_response :unprocessable_entity
    assert_select "#errores", text: /mayor que la existencia en Bodega Centro \(3 UND\)/
  end

  test "origen y destino deben ser distintos" do
    compra(@centro, @arroz, "3", "17.00")
    post inventario_traslados_path, params: { inventario_traslado: { bodega_origen_id: @centro.id, bodega_destino_id: @centro.id,
                                                                     producto_id: @arroz.id, cantidad: "1" } }
    assert_response :unprocessable_entity
    assert_select "#errores", text: /distinta de la bodega de origen/
  end

  test "la compra recalcula el costo promedio ponderado" do
    # arroz: costo 17.00 en la fixture, sin existencias => la primera compra fija el costo
    compra(@centro, @arroz, "10", "18.00")
    assert_equal 1_800, @arroz.reload.costo_centavos
    assert_match "Costo promedio: L 18.00", flash[:notice]

    # (10 × 18.00 + 5 × 21.00) / 15 = 19.00 (promedio entre todas las bodegas)
    compra(@norte, @arroz, "5", "21.00")
    assert_equal 1_900, @arroz.reload.costo_centavos

    movimiento = sin_tenant { MovimientoInventario.where(tipo: "compra").order(:id).last }
    assert_equal [ 2_100, "Distribuidora La Económica", "F-001" ], [ movimiento.costo_unit_centavos, movimiento.proveedor, movimiento.referencia ]
  end

  test "un ajuste sin motivo no se registra; uno que deja la existencia en negativo avisa" do
    post inventario_ajustes_path, params: { inventario_ajuste: { bodega_id: @centro.id, producto_id: @arroz.id,
                                                                 sentido: "restar", cantidad: "1", nota: "" } }
    assert_response :unprocessable_entity
    assert_select "#errores", text: /Motivo no puede estar en blanco/

    ajuste(@centro, @arroz, "restar", "2", "Producto vencido")
    assert_equal(-2_000, existencia(@centro, @arroz))
    assert_equal "La existencia quedó en negativo; revise el conteo.", flash[:aviso]
    assert_equal "Producto vencido", sin_tenant { MovimientoInventario.last.nota }
  end

  test "cantidades y costos mal escritos se rechazan con un mensaje claro (nunca Float)" do
    post inventario_compras_path, params: { inventario_compra: { bodega_id: @centro.id, producto_id: @arroz.id, cantidad: "1,5",
                                                                 costo: "17.555", proveedor: "X" } }
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Cantidad no es válida/
    assert_select "#errores li", text: /Costo unitario no es un monto válido/

    post inventario_compras_path, params: { inventario_compra: { bodega_id: @centro.id, producto_id: @arroz.id, cantidad: "0",
                                                                 costo: "17", proveedor: "X" } }
    assert_select "#errores li", text: /Cantidad debe ser mayor que 0/
    assert_equal 0, existencia(@centro, @arroz)
  end

  test "una bodega inactiva no recibe movimientos" do
    @norte.update!(activa: false)
    post inventario_compras_path, params: { inventario_compra: { bodega_id: @norte.id, producto_id: @arroz.id, cantidad: "1",
                                                                 costo: "17", proveedor: "X" } }
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Bodega no existe o no la puede usar/
  end

  private
    def compra(bodega, producto, cantidad, costo)
      post inventario_compras_path, params: { inventario_compra: { bodega_id: bodega.id, producto_id: producto.id, cantidad: cantidad,
                                                                   costo: costo, proveedor: "Distribuidora La Económica",
                                                                   referencia: "F-001" } }
      assert_redirected_to inventario_producto_kardex_path(producto, bodega_id: bodega.id)
    end

    def traslado(origen, destino, producto, cantidad)
      post inventario_traslados_path, params: { inventario_traslado: { bodega_origen_id: origen.id, bodega_destino_id: destino.id,
                                                                       producto_id: producto.id, cantidad: cantidad } }
      assert_redirected_to inventario_producto_kardex_path(producto)
    end

    def ajuste(bodega, producto, sentido, cantidad, nota)
      post inventario_ajustes_path, params: { inventario_ajuste: { bodega_id: bodega.id, producto_id: producto.id,
                                                                   sentido: sentido, cantidad: cantidad, nota: nota } }
      assert_redirected_to inventario_producto_kardex_path(producto, bodega_id: bodega.id)
    end
end
