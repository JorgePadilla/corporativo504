require "test_helper"

# Fase 2 de contabilidad: el barrido contabiliza lo que el POS guardó (Contabilidad::Barrido y Contabilidad::Fuentes),
# con los servicios reales del POS. Cada partida cuadra, sale una sola vez (aunque el barrido corra de nuevo) y la
# anulación es su espejo. Inventario y costo de venta salen del kardex.
class Contabilidad::PartidasAutomaticasTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper
  include ComprasPruebasHelper
  include ConteosPruebasHelper
  include ActiveJob::TestHelper

  RTN = "08019005123499"

  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # Caja 1, Tienda Centro, fondo L 500
    activar_contabilidad!(@empresa)
    entrada!(productos(:arroz), 20_000)   # carga sin compra: 20 × L 17.00 = L 340.00
    entrada!(productos(:frijol), 10_000)
  end

  def en_tenant(&) = con_tenant(@empresa, &)
  def linea(producto, cantidad = 1_000) = { producto: productos(producto), cantidad_milesimas: cantidad, descuento_centavos: 0 }

  def cobrar!(lineas: [ linea(:arroz, 2_000) ], forma: :efectivo, sesion: @sesion, usuario: usuarios(:cajero), **opciones)
    Ventas::Cobrar.new(sesion_caja: sesion, usuario: usuario).cobrar!(lineas: lineas, forma: forma, **opciones).factura
  end

  def anular!(documento) = Facturacion::Anulacion.new(factura: documento, usuario: usuarios(:supervisor)).anular!(motivo: "Prueba")

  def contar_partidas = en_tenant { Partida.count }

  test "factura en efectivo: caja contra ventas e ISV, y el costo del kardex contra el inventario; una sola vez" do
    factura = cobrar!(efectivo_recibido_centavos: 5_000)
    resultado = barrer!(@empresa)
    assert_equal 2, resultado.contabilizadas, "la factura y la carga de inventario"

    partida = partida_de(factura, "emision")
    assert_equal [ [ "110101", 4_300, 0 ], [ "110301", 0, 3_400 ], [ "210301", 0, 561 ], [ "410101", 0, 3_739 ], [ "510101", 3_400, 0 ] ],
                 asientos(partida)
    en_tenant do
      assert partida.estado_contabilizada? && partida.tipo_automatica?
      assert_equal @sesion.id, partida.sesion_caja_id
      assert_equal tiendas(:centro).id, partida.tienda_id
      assert_equal Reportes::Periodo.hoy, partida.fecha
      assert_equal [ -3_400 ], PartidaKardex.where(partida: partida).pluck(:valor_centavos)
    end

    antes = contar_partidas
    assert_equal 0, barrer!(@empresa).contabilizadas, "el segundo barrido no encuentra nada"
    assert_equal antes, contar_partidas
    assert_empty Contabilidad::Barrido.new(@empresa).pendientes
  end

  test "tarjeta y transferencia van a tarjetas por liquidar y al banco" do
    tarjeta = cobrar!(forma: :tarjeta, referencia: "VOUCHER-1")
    transferencia = cobrar!(lineas: [ linea(:frijol) ], forma: :transferencia, referencia: "TR-99")
    barrer!(@empresa)

    assert_includes asientos(partida_de(tarjeta, "emision")), [ "110202", 4_300, 0 ]
    assert_equal [ [ "11010301", 2_800, 0 ], [ "110301", 0, 2_000 ], [ "410103", 0, 2_800 ], [ "510101", 2_000, 0 ] ],
                 asientos(partida_de(transferencia, "emision")), "frijol exento: sin ISV"
  end

  test "anular la factura en el turno: el espejo de su emisión; la caja del turno queda en cero" do
    factura = cobrar!
    barrer!(@empresa)
    anular!(factura)
    barrer!(@empresa)

    emision = asientos(partida_de(factura, "emision"))
    anulacion = asientos(partida_de(factura.reload, "anulacion"))
    assert_equal emision.map { |c, d, h| [ c, h, d ] }.sort, anulacion
    assert_equal 0, saldo_enlace(@empresa, :caja, sesion: @sesion)
    assert_equal @sesion.id, partida_de(factura, "anulacion").sesion_caja_id
  end

  test "anular la factura de un turno ya cerrado no entra en ese turno" do
    factura = cobrar!
    en_tenant { @sesion.reload.cerrar!(efectivo_contado_centavos: 50_000 + 4_300) }
    anular!(factura)
    barrer!(@empresa)

    assert_nil partida_de(factura.reload, "anulacion").sesion_caja_id
    assert_equal 4_300, saldo_enlace(@empresa, :caja, sesion: @sesion), "contado − fondo del turno"
  end

  test "nota de crédito: devoluciones e ISV contra lo devuelto; la mercadería vuelve al costo de la factura; su anulación es el espejo" do
    factura = cobrar!(lineas: [ linea(:arroz, 3_000) ], cliente_documento: RTN, cliente_nombre: "Constructora del Norte")
    nc = Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
    clave = nc.lineas.first.clave
    nota = nc.emitir!(cantidades: { clave => 1_000 }, motivo: "Devolución", forma_pago: "efectivo")
    barrer!(@empresa)

    assert_equal [ [ "110101", 0, 2_150 ], [ "110301", 1_700, 0 ], [ "210301", 280, 0 ], [ "410106", 1_870, 0 ], [ "510101", 0, 1_700 ] ],
                 asientos(partida_de(nota, "emision"))

    anular!(nota)
    barrer!(@empresa)
    assert_equal asientos(partida_de(nota, "emision")).map { |c, d, h| [ c, h, d ] }.sort, asientos(partida_de(nota.reload, "anulacion"))
  end

  test "recibo: venta por facturar; al facturarlo se reclasifica sin caja; anular la factura lo devuelve y refacturarlo lo reclasifica otra vez" do
    recibo = Ventas::EmitirRecibo.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                                 .emitir!(lineas: [ linea(:arroz, 2_000) ], forma: :efectivo, efectivo_recibido_centavos: 5_000).recibo
    barrer!(@empresa)
    assert_equal [ [ "110101", 4_300, 0 ], [ "110301", 0, 3_400 ], [ "210303", 0, 561 ], [ "410105", 0, 3_739 ], [ "510101", 3_400, 0 ] ],
                 asientos(partida_de(recibo, "emision"))

    facturar = -> { Ventas::FacturarRecibo.new(recibo: recibo.reload, sesion_caja: @sesion, usuario: usuarios(:cajero)).facturar!.factura }
    primera = facturar.call
    barrer!(@empresa)
    reclasificacion = [ [ "210301", 0, 561 ], [ "210303", 561, 0 ], [ "410101", 0, 3_739 ], [ "410105", 3_739, 0 ] ]
    assert_equal reclasificacion, asientos(partida_de(primera, "emision"))
    assert_nil partida_de(primera, "emision").sesion_caja_id, "el dinero ya entró con el recibo"
    assert_equal 0, saldo_enlace(@empresa, :ventas_por_facturar)

    anular!(primera)
    segunda = facturar.call
    barrer!(@empresa)
    assert_equal reclasificacion.map { |c, d, h| [ c, h, d ] }.sort, asientos(partida_de(primera.reload, "anulacion"))
    assert_equal reclasificacion, asientos(partida_de(segunda, "emision"))
    assert_equal 0, saldo_enlace(@empresa, :ventas_por_facturar)
    assert_equal(-561, saldo_enlace(@empresa, :isv_15), "el ISV de la factura vigente, una sola vez")
    assert_equal 4_300, saldo_enlace(@empresa, :caja, sesion: @sesion), "el efectivo entró una vez, con el recibo"
  end

  test "recibo anulado: el espejo, y la mercadería vuelve" do
    recibo = Ventas::EmitirRecibo.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).emitir!(lineas: [ linea(:frijol) ], forma: :tarjeta).recibo
    en_tenant { Recibo.find(recibo.id).anular!(usuario: usuarios(:supervisor), motivo: "Error") }
    barrer!(@empresa)

    emision = asientos(partida_de(recibo, "emision"))
    assert_includes emision, [ "110202", 2_800, 0 ]
    assert_equal emision.map { |c, d, h| [ c, h, d ] }.sort, asientos(partida_de(recibo.reload, "anulacion"))
  end

  test "cierre con faltante y con sobrante; entradas y salidas de caja; todo con la sesión del turno" do
    en_tenant do
      MovimientoCaja.registrar!(sesion_caja: @sesion, tipo: :entrada, monto_centavos: 10_000, motivo: "Cambio del banco", usuario: usuarios(:cajero))
      MovimientoCaja.registrar!(sesion_caja: @sesion, tipo: :salida, monto_centavos: 2_500, motivo: "Hielo", usuario: usuarios(:cajero))
    end
    cobrar!
    en_tenant { @sesion.reload.cerrar!(efectivo_contado_centavos: 50_000 + 10_000 - 2_500 + 4_300 - 300) }
    barrer!(@empresa)

    assert_equal [ [ "110101", 0, 300 ], [ "610116", 300, 0 ] ], asientos(partida_de(@sesion, "cierre"))
    assert_equal 10_000 - 2_500 + 4_300 - 300, saldo_enlace(@empresa, :caja, sesion: @sesion), "contado − fondo"
    assert_equal(-7_500, saldo_enlace(@empresa, :efectivo_por_clasificar))

    otra = con_tenant(@empresa) { SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:supervisor), fondo_inicial_centavos: 10_000) }
    en_tenant { otra.cerrar!(efectivo_contado_centavos: 10_050) }
    barrer!(@empresa)
    assert_equal [ [ "110101", 50, 0 ], [ "420101", 0, 50 ] ], asientos(partida_de(otra, "cierre"))
  end

  test "caja chica: el fondo nuevo, un gasto a su categoría y la reposición desde la caja con la sesión del turno" do
    caja = caja_chica!(tiendas(:centro), fondo: 100_000)
    cobrar!(efectivo_recibido_centavos: 50_000)
    en_tenant do
      gasto = operacion_chica(caja, usuarios(:admin), tipo: "gasto", monto: "120.00", categoria: "combustible", descripcion: "Gasolina")
      assert gasto.guardar, gasto.errors.full_messages.to_sentence
      reposicion = operacion_chica(caja, usuarios(:admin), sesion_caja: @sesion, tipo: "reposicion", origen: "caja", monto: "120.00",
                                   descripcion: "Reposición")
      assert reposicion.guardar, reposicion.errors.full_messages.to_sentence
    end
    barrer!(@empresa)

    assert_equal [ [ "110102", 100_000, 0 ], [ "110104", 0, 100_000 ] ], asientos(partida_de(caja, "fondo"))
    gasto, reposicion = en_tenant { MovimientoCajaChica.order(:id).to_a }
    assert_equal [ [ "110102", 0, 12_000 ], [ "610110", 12_000, 0 ] ], asientos(partida_de(gasto, "registro"))
    assert_equal [ [ "110101", 0, 12_000 ], [ "110102", 12_000, 0 ] ], asientos(partida_de(reposicion, "registro"))
    assert_equal @sesion.id, partida_de(reposicion, "registro").sesion_caja_id
    assert_nil en_tenant { Partida.find_by(origen_type: "MovimientoCaja") }, "la salida de caja la contabiliza la caja chica"
    assert_equal 100_000, saldo_enlace(@empresa, :caja_chica)

    en_tenant do
      caja.reload.fondo_centavos = 150_000
      refute caja.valid?
      assert_match "ajuste", caja.errors[:fondo_centavos].join
    end
  end

  test "compra, consumo interno, ajuste, conteo y traslados: el inventario de cada tienda sigue al kardex" do
    en_tenant do
      compra = Inventario::Compra.new(bodegas: Bodega.all, usuario: usuarios(:bodeguero), bodega_id: bodegas(:centro).id, proveedor: "Distribuidora",
                                      referencia: "F-100", lineas: [ { producto_id: productos(:arroz).id, cantidad: "10", costo: "18" } ])
      assert compra.guardar, compra.errors.full_messages.to_sentence
      @orden = OrdenConsumo.registrar!(bodega: bodegas(:centro), usuario: usuarios(:admin), nota: "Limpieza",
                                       lineas: [ { producto: productos(:frijol), cantidad_milesimas: 1_000 } ]).orden
      assert Inventario::Ajuste.new(bodegas: Bodega.all, usuario: usuarios(:admin), bodega_id: bodegas(:centro).id,
                                    producto_id: productos(:frijol).id, sentido: "restar", cantidad: "2", nota: "Merma").guardar
      assert Inventario::Traslado.new(bodegas: Bodega.all, usuario: usuarios(:admin), bodega_origen_id: bodegas(:centro).id,
                                      bodega_destino_id: bodegas(:norte).id, producto_id: productos(:frijol).id, cantidad: "3").guardar
      @trastienda = Bodega.create!(tienda: tiendas(:centro), nombre: "Trastienda")
      assert Inventario::Traslado.new(bodegas: Bodega.all, usuario: usuarios(:admin), bodega_origen_id: bodegas(:centro).id,
                                      bodega_destino_id: @trastienda.id, producto_id: productos(:frijol).id, cantidad: "1").guardar
    end
    orden = @orden
    trastienda = @trastienda
    conteo = abrir_conteo!(bodegas(:centro), usuarios(:bodeguero))
    contar!(conteo, productos(:arroz).codigo, cantidad: "31")
    cerrar_conteo!(conteo)
    en_tenant { Inventario::Conteo::Flujo.aplicar!(ConteoInventario.find(conteo.id), usuarios(:admin)) }
    barrer!(@empresa)

    compra_registrada = en_tenant { Compra.last }
    assert_equal [ [ "110301", 18_000, 0 ], [ "210201", 0, 18_000 ] ], asientos(partida_de(compra_registrada, "recepcion"))
    assert_equal [ [ "110301", 0, 2_000 ], [ "510103", 2_000, 0 ] ], asientos(partida_de(orden, "consumo"))
    traslado = en_tenant { Partida.find_by!(origen_type: "MovimientoInventario", evento: "traslado") }
    en_tenant do
      assert_equal [ [ tiendas(:centro).id, 0, 6_000 ], [ tiendas(:norte).id, 6_000, 0 ] ].sort,
                   traslado.lineas.map { |l| [ l.tienda_id, l.debe_centavos, l.haber_centavos ] }.sort
      assert_equal 1, Partida.where(evento: "traslado").count, "el traslado a la trastienda (misma tienda) no lleva partida"
      assert PartidaKardex.joins(:movimiento_inventario).where(partida_id: nil, movimientos_inventario: { bodega_id: trastienda.id }).exists?
      assert Partida.exists?(evento: "ajuste")
      assert Partida.exists?(origen: ConteoInventario.find(conteo.id), evento: "aplicacion")
    end

    %i[centro norte].each do |t|
      kardex = en_tenant { Contabilidad::ValorKardex.suma(MovimientoInventario.where(bodega_id: Bodega.where(tienda: tiendas(t)).select(:id))) }
      assert_equal kardex, saldo_enlace(@empresa, :inventario, tienda: tiendas(t)), "inventario de #{t} = kardex"
    end
    assert_empty Contabilidad::Barrido.new(@empresa).pendientes
  end

  test "si una partida falla, la venta sigue; el error queda anotado, se reintenta y se resuelve" do
    en_tenant { CuentaEnlace.find_by!(clave: "isv_15", tienda_id: nil).delete }
    factura = cobrar!
    assert factura.persisted?, "el POS no depende de la contabilidad"

    resultado = barrer!(@empresa, permitir_errores: true)
    assert_equal 1, resultado.errores
    error = en_tenant { ErrorContabilizacion.abiertos.sole }
    assert_equal [ "Factura", factura.id, "emision" ], [ error.origen_type, error.origen_id, error.evento ]
    assert_match "isv_15", error.mensaje
    en_tenant { refute PartidaKardex.exists?(movimiento_inventario_id: MovimientoInventario.where(referencia: factura.numero).select(:id)) }

    barrer!(@empresa, permitir_errores: true)
    assert_equal 2, en_tenant { error.reload.intentos }

    en_tenant { CuentaEnlace.create!(clave: "isv_15", cuenta_contable: CuentaContable.codigo!("210301")) }
    barrer!(@empresa)
    assert partida_de(factura, "emision")
    assert en_tenant { error.reload.resuelto_at }
  end

  test "pausada no contabiliza; activar con fecha pasada contabiliza lo anterior (backfill) igual que en vivo" do
    @empresa.update!(contabilidad_pausada_at: Time.current)
    factura = cobrar!
    assert_equal 0, Contabilidad::Barrido.run!(@empresa).contabilizadas

    @empresa.update!(contabilidad_pausada_at: nil)
    assert_enqueued_with(job: Contabilidad::BarridoJob, args: [ @empresa.id ]) { Contabilidad::Activacion.new(@empresa).ejecutar! }
    perform_enqueued_jobs(only: Contabilidad::BarridoJob)
    assert_equal [ [ "110101", 4_300, 0 ], [ "110301", 0, 3_400 ], [ "210301", 0, 561 ], [ "410101", 0, 3_739 ], [ "510101", 3_400, 0 ] ],
                 asientos(partida_de(factura, "emision"))
    assert_equal 0, barrer!(@empresa).contabilizadas
  end

  test "lo anterior a la fecha de inicio no se contabiliza" do
    factura = cobrar!
    con_tenant(@empresa) { Factura.where(id: factura.id).update_all(created_at: 2.months.ago) }
    barrer!(@empresa)
    assert_nil en_tenant { Partida.find_by(origen: factura) }
  end

  test "aislamiento: el kardex contabilizado es de su empresa" do
    otra = empresas(:secundaria)
    activar_contabilidad!(otra)
    entrada!(productos(:clavos), 1_000, bodega: bodegas(:segunda))
    barrer!(@empresa)
    barrer!(otra)

    assert_aislado PartidaKardex, propia: @empresa, ajena: otra
  end
end
