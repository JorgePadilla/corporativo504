require "test_helper"

# Criterio de docs/PLAN.md: "Inventario: Venta, compra, traslado, ajuste, anulación y devolución →
# Existencias = suma del kardex por bodega". Cada movimiento entra por su pantalla real y con su rol, sin dobles:
# compra, traslado y ajuste por el inventario (bodeguero); la venta por el cobro del POS (cajera, Ventas::Cobrar);
# la anulación y la devolución con nota de crédito por fiscal (supervisor).
class Inventario::KardexPorBodegaTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper

  setup do
    @centro = bodegas(:centro)
    @norte = bodegas(:norte)
    @arroz = productos(:arroz)
    @frijol = productos(:frijol)
    @cerveza = productos(:cerveza)
    iniciar_sesion(usuarios(:bodeguero))
  end

  test "venta, compra, traslado, ajuste, anulación y devolución: existencias = suma del kardex en cada bodega" do
    # Compras (pantalla del inventario, bodeguero)
    compra(@centro, @arroz, "24", "17.00")
    compra(@centro, @frijol, "50.5", "20.00")
    compra(@centro, @cerveza, "12", "22.00")
    compra(@norte, @arroz, "6", "18.00")
    cerrar_sesion

    # Ventas (cobro del POS en la Caja 1, que descuenta de la Bodega Centro)
    iniciar_sesion(usuarios(:cajero))
    venta_a = cobrar([ [ @arroz, "3" ], [ @frijol, "2.25" ] ])
    venta_b = cobrar([ [ @arroz, "4" ], [ @cerveza, "2" ], [ @frijol, "1.5" ] ],
                     cliente_documento: "0501-9005-123499", cliente_nombre: "Distribuidora del Norte, S.A.")
    cerrar_sesion

    # Anulación de la venta A y devolución parcial de la B con nota de crédito (fiscal, supervisor)
    iniciar_sesion(usuarios(:supervisor))
    post fiscal_anulaciones_path(venta_a), params: { motivo: "Cliente se arrepintió" }
    assert_redirected_to fiscal_factura_path(venta_a)
    assert sin_tenant { venta_a.reload.anulada? }
    post fiscal_crear_nota_credito_path(venta_b), params: {
      cantidades: { clave(@arroz) => "1", clave(@frijol) => "0.5" }, motivo: "Producto dañado", forma_pago: "efectivo",
      sesion_caja_id: sesiones_caja(:abierta).id
    }
    nota = sin_tenant { Factura.nota_credito.sole }
    assert_redirected_to fiscal_factura_path(nota)
    cerrar_sesion

    # Traslados y ajustes (pantalla del inventario, bodeguero)
    iniciar_sesion(usuarios(:bodeguero))
    traslado(@centro, @norte, @arroz, "5")
    traslado(@centro, @norte, @frijol, "10.25")
    traslado(@norte, @centro, @arroz, "1")
    ajuste(@centro, @frijol, "restar", "0.5", "Bolsa rota")
    ajuste(@norte, @arroz, "sumar", "2", "Conteo físico")

    tipos = sin_tenant { MovimientoInventario.distinct.pluck(:tipo) }
    assert_equal %w[ajuste anulacion compra devolucion traslado_entrada traslado_salida venta], tipos.sort

    # Cada documento fiscal dejó su rastro en el kardex con su número
    referencias = sin_tenant { MovimientoInventario.where(referencia: [ venta_a.numero, venta_b.numero, nota.numero ]).order(:id).pluck(:referencia, :tipo, :producto_id, :cantidad_milesimas) }
    assert_equal [ [ venta_a.numero, "venta", @arroz.id, -3_000 ], [ venta_a.numero, "venta", @frijol.id, -2_250 ],
                   [ venta_b.numero, "venta", @arroz.id, -4_000 ], [ venta_b.numero, "venta", @cerveza.id, -2_000 ],
                   [ venta_b.numero, "venta", @frijol.id, -1_500 ],
                   [ venta_a.numero, "anulacion", @arroz.id, 3_000 ], [ venta_a.numero, "anulacion", @frijol.id, 2_250 ],
                   [ nota.numero, "devolucion", @arroz.id, 1_000 ], [ nota.numero, "devolucion", @frijol.id, 500 ] ], referencias

    # Existencias = suma del kardex en cada bodega y producto (y no hay existencias sin kardex ni al revés)
    sumas = sin_tenant { MovimientoInventario.group(:bodega_id, :producto_id).sum(:cantidad_milesimas) }
    existencias = sin_tenant { Existencia.pluck(:bodega_id, :producto_id, :cantidad_milesimas).to_h { |b, p, c| [ [ b, p ], c ] } }
    assert_equal sumas, existencias

    # Cifras a mano. Arroz centro: 24 − 3 − 4 + 3 (anulación) + 1 (devolución) − 5 + 1 = 17; norte: 6 + 5 − 1 + 2 = 12
    assert_equal 17_000, existencia(@centro, @arroz)
    assert_equal 12_000, existencia(@norte, @arroz)
    # Frijol centro: 50.5 − 2.25 − 1.5 + 2.25 + 0.5 − 10.25 − 0.5 = 38.75; norte 10.25
    assert_equal 38_750, existencia(@centro, @frijol)
    assert_equal 10_250, existencia(@norte, @frijol)
    # Cerveza centro: 12 − 2 = 10
    assert_equal 10_000, existencia(@centro, @cerveza)

    # La pantalla de existencias y el kardex muestran lo mismo
    get inventario_existencias_path(bodega_id: @centro.id, q: "Arroz")
    assert_select "#existencias td", text: "17 UND"
    get inventario_producto_kardex_path(@frijol, bodega_id: @centro.id)
    assert_select "#saldo-final", text: "38.75 LB"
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
    def clave(producto) = "#{producto.id}-#{producto.precio_centavos}"

    # Cobro real del POS en efectivo (POST /pos/cajas/:caja_id/cobros → Ventas::Cobrar). Devuelve la factura.
    def cobrar(lineas, **cliente)
      antes = sin_tenant { Factura.count }
      post pos_cobros_path(cajas(:caja1)), params: {
        lineas: lineas.map { |producto, cantidad| { producto_id: producto.id, cantidad: cantidad, descuento: "" } },
        forma: "efectivo", efectivo_recibido: "500", **cliente
      }
      assert_response :see_other
      assert_equal antes + 1, sin_tenant { Factura.count }, "el cobro no emitió la factura"
      sin_tenant { Factura.order(:id).last }
    end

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
