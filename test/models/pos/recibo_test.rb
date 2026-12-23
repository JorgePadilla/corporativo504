require "test_helper"

# Recibo sin CAI convertible a factura (docs/DECISIONES.md, 22 de diciembre de 2026): Ventas::EmitirRecibo,
# Ventas::FacturarRecibo, Recibo#anular! y la anulación de la factura que salió de un recibo.
class PosReciboTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper

  RTN = "08019005123499"

  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # Caja 1 (000-001), Tienda Centro, la cajera
    entrada!(productos(:arroz), 10_000)
    entrada!(productos(:frijol), 10_000)
  end

  def linea(producto, cantidad = 1_000, descuento = 0)
    { producto: producto.is_a?(Symbol) ? productos(producto) : producto, cantidad_milesimas: cantidad, descuento_centavos: descuento }
  end

  def emitir!(lineas: [ linea(:arroz, 2_000) ], forma: :efectivo, usuario: usuarios(:cajero), sesion: @sesion, **opciones)
    Ventas::EmitirRecibo.new(sesion_caja: sesion, usuario: usuario).emitir!(lineas: lineas, forma: forma, **opciones)
  end

  def facturar!(recibo, sesion: @sesion, usuario: usuarios(:cajero), **opciones)
    Ventas::FacturarRecibo.new(recibo: recibo, sesion_caja: sesion, usuario: usuario).facturar!(**opciones)
  end

  def contar = sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count, Recibo.count ] }
  def serie = con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :factura) }
  def esperado = con_tenant(@empresa) { @sesion.reload.efectivo_esperado_actual_centavos }
  def cierre = con_tenant(@empresa) { CierreSesion.find(@sesion.id) }

  def abrir_supervisor_en(caja)
    con_tenant(@empresa) { SesionCaja.abrir!(caja: caja, usuario: usuarios(:supervisor), fondo_inicial_centavos: 10_000) }
  end

  test "emite el recibo: correlativo propio, líneas con precio y costo de ese momento, pago y stock, sin CAI" do
    resultado = emitir!(lineas: [ linea(:arroz, 2_000), linea(:frijol, 1_000, 200) ], efectivo_recibido_centavos: 20_000)
    recibo = resultado.recibo

    con_tenant(@empresa) do
      assert_equal 1, recibo.numero
      assert_equal "R-000-001-00000001", recibo.referencia
      assert_predicate recibo, :estado_pendiente?
      assert_equal 2 * 2_150 + 2_800 - 200, recibo.total_centavos
      assert_equal 200, recibo.descuento_centavos
      assert_equal 20_000 - recibo.total_centavos, recibo.vuelto_centavos
      items = recibo.items.order(:id)
      assert_equal [ 2_150, 2_800 ], items.map(&:precio_unit_centavos)
      assert_equal [ 1_700, productos(:frijol).costo_centavos ], items.map(&:costo_unit_centavos)
      assert_equal %w[g15 exento], items.map(&:tipo_isv)
      assert_equal [ [ "venta", -2_000 ], [ "venta", -1_000 ] ],
                   MovimientoInventario.where(referencia: recibo.referencia).order(:id).map { |m| [ m.tipo, m.cantidad_milesimas ] }
    end
    assert_equal 0, serie, "no consume la serie del SAR"
    assert_equal 0, sin_tenant { Factura.count }
    assert_equal 8_000, stock_de(productos(:arroz))
    refute_predicate resultado, :repetida?
  end

  test "el correlativo es por caja y sin huecos; un rechazo no consume número" do
    assert_equal "R-000-001-00000001", emitir!.recibo.referencia
    assert_raises(Ventas::Error) { emitir!(efectivo_recibido_centavos: 100) } # no alcanza
    assert_equal "R-000-001-00000002", emitir!.recibo.referencia

    caja2 = abrir_supervisor_en(cajas(:caja2))
    otro = emitir!(sesion: caja2, usuario: usuarios(:supervisor))
    assert_equal "R-000-002-00000001", otro.recibo.referencia
  end

  test "la base no deja dos recibos con el mismo número en la misma caja (respaldo del correlativo)" do
    recibo = emitir!.recibo
    copia = recibo.attributes.except("id", "token_cobro", "referencia").merge("referencia" => "R-copia")
    assert_raises(ActiveRecord::RecordNotUnique) { sin_tenant { Recibo.insert_all!([ copia ]) } }
  end

  test "a crédito no: un recibo se cobra al emitirlo" do
    antes = contar
    error = assert_raises(Ventas::Error) { emitir!(forma: :credito) }
    assert_equal antes, contar
    assert_match "efectivo, tarjeta o transferencia", error.message
  end

  test "tarjeta: guarda la referencia del voucher y no lleva vuelto" do
    recibo = emitir!(forma: :tarjeta, referencia: " POS-778 ").recibo
    assert_equal "POS-778", recibo.referencia_pago
    assert_nil recibo.efectivo_recibido_centavos
  end

  test "doble clic con el mismo token: devuelve el mismo recibo sin cobrar ni descontar otra vez" do
    token = SecureRandom.urlsafe_base64(24)
    primero = emitir!(token_cobro: token).recibo
    antes = contar
    segundo = emitir!(token_cobro: token)
    assert_equal antes, contar
    assert_predicate segundo, :repetida?
    assert_equal primero, segundo.recibo
  end

  test "un token que ya emitió un recibo no cobra una factura, y al revés" do
    token = SecureRandom.urlsafe_base64(24)
    emitir!(token_cobro: token)
    error = assert_raises(Ventas::Error) do
      Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                    .cobrar!(lineas: [ linea(:arroz) ], forma: :efectivo, token_cobro: token)
    end
    assert_match "ya cobró la venta con el recibo R-000-001-00000001", error.message

    otro = SecureRandom.urlsafe_base64(24)
    Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).cobrar!(lineas: [ linea(:arroz) ], forma: :efectivo, token_cobro: otro)
    assert_raises(Ventas::Error) { emitir!(token_cobro: otro) }
  end

  test "el límite de descuento aplica igual: sin autorización no emite; con el PIN del supervisor sí y queda registrado" do
    sin_tenant { @empresa.update!(descuento_libre_pct: 50) }
    assert_raises(Ventas::DescuentoRequiereAutorizacion) { emitir!(lineas: [ linea(:arroz, 1_000, 1_000) ]) }

    usuarios(:supervisor).update!(pin: "4821", pin_confirmation: "4821")
    recibo = emitir!(lineas: [ linea(:arroz, 1_000, 1_000) ], autorizador: usuarios(:supervisor), pin: "4821").recibo
    assert_equal usuarios(:supervisor), recibo.descuento_autorizado_por
    assert_equal 50, recibo.descuento_porcentaje

    factura = facturar!(recibo).factura
    autorizacion = sin_tenant { AutorizacionDescuento.find_by!(factura: factura) }
    assert_equal [ usuarios(:supervisor), usuarios(:cajero), 50 ], [ autorizacion.autorizado_por, autorizacion.usuario, autorizacion.porcentaje ]
  end

  test "el cuadre del turno suma el recibo una sola vez, también después de facturarlo" do
    antes = esperado
    recibo = emitir!(lineas: [ linea(:arroz, 2_000) ]).recibo
    assert_equal antes + 4_300, esperado
    assert_equal [ 1, 4_300 ], [ cierre.recibos, cierre.recibos_centavos ]

    factura = facturar!(recibo).factura
    assert_equal antes + 4_300, esperado, "la factura del recibo no se cuenta otra vez"
    pago = sin_tenant { factura.pagos.sole }
    assert_equal [ "efectivo", 4_300 ], [ pago.forma, pago.monto_centavos ]
  end

  test "facturado en el turno de otra caja de la tienda: el dinero queda en el turno del recibo" do
    recibo = emitir!(forma: :tarjeta).recibo
    otra = abrir_supervisor_en(cajas(:caja2))
    factura = facturar!(recibo, sesion: otra, usuario: usuarios(:supervisor)).factura

    assert_equal 4_300, cierre.tarjeta
    assert_equal 0, con_tenant(@empresa) { CierreSesion.find(otra.id).tarjeta }
    assert_equal "000-002-01-00000001", factura.numero
  end

  test "facturar: una factura con CAI y exactamente las líneas del recibo, sin mover kardex" do
    recibo = emitir!(lineas: [ linea(:arroz, 2_000), linea(:frijol, 1_000, 200) ]).recibo
    sin_tenant { productos(:arroz).update!(precio_centavos: 9_999, nombre: "Arroz caro") } # el catálogo cambió después
    movimientos = sin_tenant { MovimientoInventario.count }

    resultado = facturar!(recibo, cliente_documento: RTN, cliente_nombre: "Distribuidora, S.A.")
    factura = resultado.factura

    con_tenant(@empresa) do
      assert_equal "000-001-01-00000001", factura.numero
      assert_equal recibo.total_centavos, factura.total_centavos
      assert_equal [ [ "Arroz Progreso 1 lb", 2_150, 2_000, 0 ], [ productos(:frijol).nombre, 2_800, 1_000, 200 ] ],
                   factura.items.order(:id).map { |i| [ i.descripcion, i.precio_unit_centavos, i.cantidad_milesimas, i.descuento_centavos ] }
      assert_equal RTN, factura.cliente_rtn
      assert_predicate recibo.reload, :estado_facturado?
      assert_equal factura, recibo.factura
    end
    assert_equal movimientos, sin_tenant { MovimientoInventario.count }, "la conversión no mueve kardex"
    refute_predicate resultado, :repetida?
  end

  test "facturar dos veces (doble clic) devuelve la misma factura sin consumir otro número" do
    recibo = emitir!.recibo
    factura = facturar!(recibo).factura
    segundo = assert_no_difference(-> { serie }) { facturar!(recibo) }
    assert_predicate segundo, :repetida?
    assert_equal factura, segundo.factura
  end

  test "sin datos nuevos, la factura lleva el cliente del recibo" do
    recibo = emitir!(cliente_documento: RTN, cliente_nombre: "Distribuidora, S.A.").recibo
    assert_equal RTN, recibo.cliente_rtn
    assert_equal RTN, facturar!(recibo).factura.cliente_rtn
  end

  test "facturar exige una caja abierta de la misma tienda y un CAI vigente" do
    recibo = emitir!.recibo
    norte = con_tenant(@empresa) { SesionCaja.abrir!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 0) }
    error = assert_raises(Ventas::Error) { facturar!(recibo, sesion: norte, usuario: usuarios(:admin)) }
    assert_match "factúrelo en una caja de esa tienda", error.message

    sin_tenant { cai_rangos(:caja1_factura).update_columns(fecha_limite: Date.current - 1) }
    assert_raises(Facturacion::Error) { facturar!(recibo) }
    con_tenant(@empresa) { assert_predicate recibo.reload, :estado_pendiente? }
    assert_equal 0, sin_tenant { Factura.count }
  end

  test "anular el recibo pendiente devuelve el stock y deja de contar en el cuadre; el número queda usado" do
    antes = esperado
    recibo = emitir!(lineas: [ linea(:arroz, 3_000) ]).recibo
    assert_equal 7_000, stock_de(productos(:arroz))

    con_tenant(@empresa) { recibo.anular!(usuario: usuarios(:supervisor), motivo: "Se cobró dos veces") }

    con_tenant(@empresa) do
      assert_predicate recibo.reload, :estado_anulado?
      assert_equal usuarios(:supervisor), recibo.anulado_por
    end
    assert_equal 10_000, stock_de(productos(:arroz))
    assert_equal antes, esperado
    assert_equal "R-000-001-00000002", emitir!.recibo.referencia
  end

  test "solo admin o supervisor anula, con motivo, y un recibo facturado no se anula" do
    recibo = emitir!.recibo
    con_tenant(@empresa) do
      assert_raises(Ventas::Error) { recibo.anular!(usuario: usuarios(:cajero), motivo: "x") }
      assert_raises(Ventas::Error) { recibo.anular!(usuario: usuarios(:supervisor), motivo: " ") }
    end
    factura = facturar!(recibo).factura
    error = con_tenant(@empresa) { assert_raises(Ventas::Error) { recibo.anular!(usuario: usuarios(:supervisor), motivo: "x") } }
    assert_match "ya se facturó (#{factura.numero}): anule primero la factura", error.message
  end

  test "servicio con receta: el recibo gasta los insumos y anularlo los devuelve" do
    guantes = insumo!("GUANTE-M", "Guantes (par)", costo: 500)
    entrada!(guantes, 10_000)
    limpieza = servicio!("LIMP-01", "Limpieza", precio: 80_000, receta: { guantes => 2_000 })
    recibo = emitir!(lineas: [ linea(limpieza) ]).recibo
    assert_equal 8_000, stock_de(guantes)
    con_tenant(@empresa) { assert_equal 1_000, recibo.items.sole.costo_unit_centavos }

    con_tenant(@empresa) { recibo.anular!(usuario: usuarios(:supervisor), motivo: "No se hizo") }
    assert_equal 10_000, stock_de(guantes)
  end

  test "anular la factura que salió de un recibo no mueve stock: el recibo vuelve a pendiente y se factura de nuevo" do
    recibo = emitir!(lineas: [ linea(:arroz, 2_000) ]).recibo
    factura = facturar!(recibo).factura
    antes = esperado

    Facturacion::Anulacion.new(factura: factura, usuario: usuarios(:supervisor)).anular!(motivo: "RTN equivocado")

    con_tenant(@empresa) { assert_predicate recibo.reload, :estado_pendiente? }
    assert_nil recibo.factura_id
    assert_equal 8_000, stock_de(productos(:arroz)), "no vuelve stock: salió con el recibo"
    assert_equal antes, esperado, "el dinero sigue en el turno del recibo"

    otra = facturar!(recibo, cliente_documento: RTN, cliente_nombre: "Distribuidora, S.A.").factura
    refute_equal factura, otra
    con_tenant(@empresa) do
      assert_equal otra, recibo.reload.factura
      # pagos.recibo_id es permanente: las dos facturas siguen diciendo que salieron del recibo (contabilidad).
      assert_equal [ recibo.id, recibo.id ], Pago.where(factura: [ factura, otra ]).pluck(:recibo_id)
    end
  end

  test "nota de crédito sobre la factura de un recibo: devuelve el stock una sola vez" do
    recibo = emitir!(lineas: [ linea(:arroz, 3_000) ]).recibo
    factura = facturar!(recibo, cliente_documento: RTN, cliente_nombre: "Distribuidora, S.A.").factura
    assert_equal 7_000, stock_de(productos(:arroz))

    Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
                            .emitir!(cantidades: { "#{productos(:arroz).id}-2150" => 1_000 }, motivo: "Bolsa rota")
    assert_equal 8_000, stock_de(productos(:arroz))
  end

  test "un recibo emitido no cambia ni se borra" do
    recibo = emitir!.recibo
    con_tenant(@empresa) do
      refute recibo.update(total_centavos: 1)
      assert_raises(ActiveRecord::ReadOnlyRecord) { recibo.delete }
      refute recibo.destroy
      assert_raises(ActiveRecord::ReadOnlyRecord) { recibo.items.first.update!(precio_unit_centavos: 1) }
    end
  end

  test "aislamiento: los recibos y sus líneas de otra empresa no se ven" do
    producto = productos(:clavos) # de la segunda empresa
    Ventas::EmitirRecibo.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                        .emitir!(lineas: [ linea(producto) ], forma: :efectivo)
    emitir!
    assert_aislado(Recibo, propia: @empresa, ajena: empresas(:secundaria))
    assert_aislado(ReciboItem, propia: @empresa, ajena: empresas(:secundaria))
  end

  test "un recibo no se factura en una caja de otra empresa" do
    recibo = emitir!.recibo
    error = assert_raises(Ventas::Error) { facturar!(recibo, sesion: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda)) }
    assert_match "Escoja una caja de esta empresa", error.message
  end
end
