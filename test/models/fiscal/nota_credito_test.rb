require "test_helper"

# Facturacion::NotaCredito: devolución con NC (06) sobre una factura con RTN, pago de lo devuelto y kardex devolucion.
class FiscalNotaCreditoTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
    @cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
  end

  def factura!(cliente: @cliente, lineas: nil)
    lineas ||= [ { producto: productos(:arroz), cantidad_milesimas: 4_000, descuento_centavos: 400 },
                 { producto: productos(:frijol), cantidad_milesimas: 2_500 } ]
    Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).emitir!(tipo: :factura, lineas: lineas, cliente: cliente)
  end

  def nc(factura, usuario: usuarios(:supervisor), sesion: @sesion)
    Facturacion::NotaCredito.new(factura: factura, sesion_caja: sesion, usuario: usuario)
  end

  def clave(producto, precio = producto.precio_centavos) = "#{producto.id}-#{precio}"

  def stock(producto, bodega = bodegas(:centro))
    con_tenant(@empresa) { Existencia.find_by(bodega: bodega, producto: producto)&.cantidad_milesimas.to_i }
  end

  test "las líneas: lo facturado por producto y precio, lo ya devuelto y lo disponible" do
    factura = factura!
    lineas = nc(factura).lineas
    assert_equal [ clave(productos(:arroz)), clave(productos(:frijol)) ], lineas.map(&:clave)
    assert_equal [ 4_000, 2_500 ], lineas.map(&:facturado_milesimas)
    assert_equal [ 0, 0 ], lineas.map(&:devuelto_milesimas)
    assert_equal [ 400, 0 ], lineas.map(&:descuento_centavos)
    assert_equal [ "LB" ], [ lineas.last.unidad ]
    assert_nil nc(factura).bloqueo
  end

  test "devolución parcial: serie 06, referencia, pago de lo devuelto y kardex devolucion (+) en la bodega de la caja" do
    factura = factura!
    nota = nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_000, clave(productos(:frijol)) => 500 },
                               motivo: "Producto dañado", forma_pago: "efectivo")

    con_tenant(@empresa) do
      assert_predicate nota, :nota_credito?
      assert_equal "000-001-06-00000001", nota.numero
      assert_equal factura, nota.factura_referencia
      assert_equal @cliente, nota.cliente
      assert_equal "Producto dañado", nota.motivo
      # 1 arroz a L 21.50 con L 1.00 de descuento (400 × 1/4) + 0.5 lb de frijol a L 28.00.
      assert_equal 2_150 - 100 + 1_400, nota.total_centavos
      assert_equal [ [ "efectivo", nota.total_centavos, nil, nil ] ],
                   nota.pagos.map { |p| [ p.forma, p.monto_centavos, p.efectivo_recibido_centavos, p.vuelto_centavos ] }
      assert_equal [ 100, 0 ], nota.items.order(:id).pluck(:descuento_centavos)
      nota.documento_fiscal.validate!
    end
    assert_equal 1_000, stock(productos(:arroz))
    assert_equal 500, stock(productos(:frijol))
    movimientos = con_tenant(@empresa) { MovimientoInventario.where(referencia: nota.numero).order(:id).to_a }
    assert_equal %w[devolucion devolucion], movimientos.map(&:tipo)
    assert_equal [ bodegas(:centro).id ] * 2, movimientos.map(&:bodega_id)
  end

  test "no se devuelve más de lo facturado menos lo ya devuelto; el último descuento cuadra" do
    factura = factura!
    nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 3_000 }, motivo: "Devolución 1")

    linea = nc(factura).lineas.first
    assert_equal 3_000, linea.devuelto_milesimas
    assert_equal 300, linea.descuento_devuelto_centavos
    assert_equal 1_000, linea.disponible_milesimas

    error = assert_raises(Facturacion::Error) { nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_001 }, motivo: "x") }
    assert_match "se pueden devolver hasta 1", error.message

    ultima = nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "Devolución 2")
    con_tenant(@empresa) { assert_equal [ 100 ], ultima.items.pluck(:descuento_centavos) }
    assert_predicate nc(factura).lineas.first, :agotada?
  end

  test "devoluciones de una en una: el descuento devuelto nunca pasa del de la factura" do
    factura = factura!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 4_000, descuento_centavos: 2 } ])
    descuentos = 4.times.map do |i|
      nota = nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "Devolución #{i + 1}")
      con_tenant(@empresa) { nota.items.sole.descuento_centavos }
    end
    assert_equal [ 1, 0, 1, 0 ], descuentos
    assert_equal 2, descuentos.sum
    assert_predicate nc(factura).lineas.first, :agotada?
  end

  test "una nota anulada ya no cuenta como devuelto" do
    factura = factura!
    nota = nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 4_000 }, motivo: "Devolución")
    Facturacion::Anulacion.new(factura: nota, usuario: usuarios(:supervisor)).anular!(motivo: "Error")
    assert_equal 0, nc(factura).lineas.first.devuelto_milesimas
  end

  test "todo devuelto: la factura ya no admite nota" do
    factura = factura!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "Devolución")
    assert_match "ya se devolvió", nc(factura).bloqueo
  end

  test "a consumidor final sin RTN se bloquea con aviso" do
    factura = factura!(cliente: nil)
    assert_equal Facturacion::NotaCredito::BLOQUEO_SIN_RTN, nc(factura).bloqueo
    error = assert_raises(Facturacion::Error) { nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "x") }
    assert_equal Facturacion::NotaCredito::BLOQUEO_SIN_RTN, error.message
    assert_equal 0, con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :nota_credito) }
  end

  test "pide motivo, cantidades, caja abierta y forma de pago; nada queda a medias" do
    factura = factura!
    sin_cambios = -> { sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] } }
    antes = sin_cambios.call

    assert_match "motivo", assert_raises(Facturacion::Error) { nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "") }.message
    assert_match "al menos una cantidad", assert_raises(Facturacion::Error) { nc(factura).emitir!(cantidades: {}, motivo: "x") }.message
    assert_match "caja con sesión abierta", assert_raises(Facturacion::Error) { nc(factura, sesion: nil).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "x") }.message
    assert_match "cómo se paga", assert_raises(Facturacion::Error) { nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "x", forma_pago: "cheque") }.message
    assert_raises(ArgumentError) { nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1.0 }, motivo: "x") }
    assert_raises(ArgumentError) { nc(factura).emitir!(cantidades: { "999-1" => 1_000 }, motivo: "x") }

    con_tenant(@empresa) { @sesion.update_columns(cerrada_at: Time.current) }
    assert_match "no tiene una sesión abierta", assert_raises(Facturacion::Error) { nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "x") }.message

    assert_equal antes, sin_cambios.call
    assert_equal 0, con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :nota_credito) }
  end

  test "solo admin y supervisor emiten notas de crédito" do
    factura = factura!
    %i[cajero bodeguero].each do |rol|
      error = assert_raises(Facturacion::Error) { nc(factura, usuario: usuarios(rol)).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "x") }
      assert_match "Solo un supervisor o un administrador", error.message
    end
    assert_predicate nc(factura, usuario: usuarios(:admin)).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "x"), :persisted?
  end

  test "la nota se emite en otra caja abierta: su CAI 06 y su bodega" do
    con_tenant(@empresa) do
      CaiRango.create!(caja: cajas(:caja_norte), cai: "9AB12C-3D4E5F-6A7B8C-9D0E1F-2A3B4C-5D", tipo_documento: "06",
                       rango_inicial: 1, rango_final: 100, fecha_limite: Date.current + 100)
    end
    sesion_norte = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:supervisor)) }
    factura = factura!
    nota = nc(factura, sesion: sesion_norte).emitir!(cantidades: { clave(productos(:frijol)) => 1_000 }, motivo: "Devolución en otra tienda")
    assert_equal "001-001-06-00000001", nota.numero
    assert_equal 1_000, stock(productos(:frijol), bodegas(:norte))
    assert_equal 0, stock(productos(:frijol), bodegas(:centro))
  end

  test "una sesión de otra empresa se rechaza; aislamiento de notas y pagos" do
    factura = factura!
    assert_raises(ArgumentError) do
      nc(factura, sesion: sesiones_caja(:segunda_abierta)).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "x")
    end
    nc(factura).emitir!(cantidades: { clave(productos(:arroz)) => 1_000 }, motivo: "x")
    crear_documento!(sesion: sesiones_caja(:segunda_abierta), lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total, efectivo_recibido_centavos: 5_000 } ])
    assert_aislado Pago, propia: @empresa, ajena: empresas(:secundaria)
    assert_aislado Factura, propia: @empresa, ajena: empresas(:secundaria)
  end
end
