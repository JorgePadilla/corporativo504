require "test_helper"

# Ventas::Cobrar: factura (fiscal) + pago + kardex en una sola transacción (docs/CONTRATOS.md).
class PosCobrarTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # Caja 1, cajero, bodega centro
  end

  def cobro(sesion = @sesion, usuario = usuarios(:cajero)) = Ventas::Cobrar.new(sesion_caja: sesion, usuario: usuario)

  def linea(producto, cantidad = 1_000, descuento = 0) = { producto: productos(producto), cantidad_milesimas: cantidad, descuento_centavos: descuento }

  def cobrar!(lineas: [ linea(:arroz) ], forma: :efectivo, **opciones) = cobro.cobrar!(lineas: lineas, forma: forma, **opciones)

  def conteos
    sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count, Existencia.sum(:cantidad_milesimas), Cliente.count ] }
  end

  def serie = con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :factura) }

  def existencia(producto, bodega = bodegas(:centro))
    con_tenant(@empresa) { Existencia.find_by(bodega: bodega, producto: productos(producto))&.cantidad_milesimas.to_i }
  end

  def kardex(producto, bodega = bodegas(:centro))
    con_tenant(@empresa) { MovimientoInventario.where(bodega: bodega, producto: productos(producto)).sum(:cantidad_milesimas) }
  end

  def comprar!(producto, cantidad)
    con_tenant(@empresa) do
      Inventario::Kardex.registrar!(bodega: bodegas(:centro), producto: productos(producto), tipo: :compra,
                                    cantidad_milesimas: cantidad, referencia: "Compra de prueba", usuario: usuarios(:admin))
    end
  end

  test "efectivo: emite la factura, guarda el pago con recibido y vuelto y descuenta el stock de la bodega de la caja" do
    comprar!(:arroz, 10_000)
    comprar!(:frijol, 5_000)

    resultado = cobrar!(lineas: [ linea(:arroz, 2_000), linea(:frijol, 1_500, 200) ], efectivo_recibido_centavos: 20_000)
    factura = resultado.factura

    con_tenant(@empresa) do
      assert_equal "000-001-01-00000001", factura.numero
      assert_equal usuarios(:cajero), factura.usuario
      assert_equal 2 * 2_150 + (4_200 - 200), factura.total_centavos, "precios del catálogo con ISV incluido, menos el descuento"
      assert_equal [ 2_000, 1_500 ], factura.items.order(:id).pluck(:cantidad_milesimas)

      pago = resultado.pago
      assert_predicate pago, :forma_efectivo?
      assert_equal factura.total_centavos, pago.monto_centavos
      assert_equal 20_000, pago.efectivo_recibido_centavos
      assert_equal 20_000 - factura.total_centavos, pago.vuelto_centavos

      movimientos = MovimientoInventario.where(referencia: factura.numero).order(:id)
      assert_equal %w[venta venta], movimientos.map(&:tipo)
      assert_equal [ bodegas(:centro) ] * 2, movimientos.map(&:bodega)
      assert_equal [ -2_000, -1_500 ], movimientos.map(&:cantidad_milesimas)
    end
    assert_equal 8_000, existencia(:arroz)
    assert_equal 3_500, existencia(:frijol)
    assert_equal kardex(:arroz), existencia(:arroz), "existencias = suma del kardex por bodega"
    assert_empty resultado.stock_negativo
    refute_predicate resultado, :repetida?
  end

  test "efectivo sin recibido: se toma el pago exacto" do
    pago = cobrar!.pago
    assert_equal 2_150, pago.efectivo_recibido_centavos
    assert_equal 0, pago.vuelto_centavos
  end

  test "tarjeta: el pago lleva la referencia y no lleva vuelto" do
    pago = cobrar!(forma: :tarjeta, referencia: " Voucher 778 ").pago
    con_tenant(@empresa) do
      assert_predicate pago, :forma_tarjeta?
      assert_equal "Voucher 778", pago.referencia
      assert_nil pago.efectivo_recibido_centavos
      assert_nil pago.vuelto_centavos
    end
  end

  test "efectivo que no alcanza: no queda factura, ni pago, ni kardex, ni número consumido" do
    antes = conteos
    error = assert_raises(Ventas::Error) { cobrar!(efectivo_recibido_centavos: 2_000) }
    assert_equal "El efectivo recibido (L 20.00) no alcanza para el total de L 21.50.", error.message
    assert_equal antes, conteos
    assert_equal 0, serie
  end

  test "forma de pago desconocida: rechazo sin factura" do
    antes = conteos
    assert_raises(Ventas::Error) { cobrar!(forma: :trueque) }
    assert_equal antes, conteos
  end

  test "si el kardex falla no queda nada: ni factura, ni pago, ni número" do
    antes = conteos
    original = Inventario::Kardex.method(:registrar!)
    Inventario::Kardex.define_singleton_method(:registrar!) { |**| raise ActiveRecord::RecordInvalid, MovimientoInventario.new }
    assert_raises(ActiveRecord::RecordInvalid) { cobrar! }
    assert_equal antes, conteos
    assert_equal 0, serie
  ensure
    Inventario::Kardex.define_singleton_method(:registrar!, original)
  end

  test "stock negativo: la venta se permite y avisa qué existencias quedaron bajo cero" do
    comprar!(:arroz, 1_000)
    resultado = cobrar!(lineas: [ linea(:arroz, 3_000), linea(:cerveza) ])

    assert_equal [ productos(:arroz).id, productos(:cerveza).id ], resultado.stock_negativo.map(&:producto_id)
    assert_equal(-2_000, existencia(:arroz))
    assert_equal(-1_000, existencia(:cerveza))
    assert_equal kardex(:cerveza), existencia(:cerveza)
  end

  test "producto por libra: cantidades con decimales; por unidad: solo enteras" do
    factura = cobrar!(lineas: [ linea(:frijol, 333), linea(:frijol, 333) ]).factura
    assert_equal 932 + 932, factura.total_centavos, "28.00 × 0.333 = 9.324 → L 9.32 por línea (invoicehn)"
    assert_equal Ventas::Cobrar.valor_linea(2_800, 333) * 2, factura.total_centavos

    error = assert_raises(Ventas::Error) { cobrar!(lineas: [ linea(:arroz, 1_500) ]) }
    assert_equal "Arroz Progreso 1 lb se vende por unidad: la cantidad debe ser entera.", error.message
  end

  test "cantidad y descuento fuera de rango se rechazan con mensaje" do
    assert_raises(Ventas::Error) { cobrar!(lineas: [ linea(:frijol, 0) ]) }
    error = assert_raises(Ventas::Error) { cobrar!(lineas: [ linea(:arroz, 1_000, 2_151) ]) }
    assert_equal "El descuento de Arroz Progreso 1 lb debe estar entre L 0.00 y L 21.50.", error.message
    assert_raises(Ventas::Error) { cobrar!(lineas: [ linea(:arroz, 1_000, -1) ]) }
    assert_raises(ArgumentError) { cobrar!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1.5 } ]) }
    assert_raises(Ventas::Error) { cobrar!(lineas: []) }
  end

  test "cantidad o efectivo recibido enormes: mensaje para el cajero y no queda nada" do
    antes = conteos
    error = assert_raises(Ventas::Error) { cobrar!(lineas: [ linea(:arroz, 10**20) ]) }
    assert_equal "La cantidad de Arroz Progreso 1 lb pasa del máximo de 1,000,000.", error.message
    error = assert_raises(Ventas::Error) { cobrar!(efectivo_recibido_centavos: 10**20) }
    assert_equal "El efectivo recibido pasa del máximo de L 1,000,000,000.00.", error.message
    assert_raises(Ventas::Error) { Pos::Monto.centavos("99999999999999999999", campo: "El efectivo recibido") }
    assert_equal Pos::Monto::MAXIMO_CENTAVOS, Pos::Monto.centavos("1,000,000,000.00")
    assert_equal antes, conteos
    assert_equal 0, serie
  end

  test "descuento total de la venta: no hay nada que cobrar" do
    error = assert_raises(Ventas::Error) { cobrar!(lineas: [ linea(:arroz, 1_000, 2_150) ]) }
    assert_match "no hay nada que cobrar", error.message
    assert_equal 0, serie
  end

  test "producto desactivado no se vende" do
    con_tenant(@empresa) { productos(:arroz).update!(activo: false) }
    error = assert_raises(Ventas::Error) { cobrar! }
    assert_match "desactivado", error.message
  end

  test "sobre L 10,000 a consumidor final: pide nombre e identidad" do
    grande = [ linea(:cerveza, 340_000) ] # L 10,200.00

    antes = conteos
    error = assert_raises(Facturacion::Error) { cobrar!(lineas: grande) }
    assert_match "ingrese el nombre y el número de identidad", error.message
    assert_equal antes, conteos

    assert_raises(Facturacion::Error) { cobrar!(lineas: grande, cliente_documento: "0801-1990-12345") }

    factura = cobrar!(lineas: grande, cliente_documento: "0801-1990-12345", cliente_nombre: "Ana Martínez").factura
    assert_equal 1_020_000, factura.total_centavos
    assert_equal "Ana Martínez", factura.cliente_nombre
    assert_equal "0801199012345", factura.cliente_identidad
    assert_nil factura.cliente_rtn
  end

  test "cliente con RTN: lo busca o lo registra con su nombre" do
    error = assert_raises(Ventas::Error) { cobrar!(cliente_documento: "0501-9005-123499") }
    assert_match "no está registrado: escriba el nombre", error.message

    factura = cobrar!(cliente_documento: "0501-9005-123499", cliente_nombre: "Distribuidora del Norte, S.A.").factura
    cliente = con_tenant(@empresa) { Cliente.find_by!(rtn: "05019005123499") }
    assert_equal cliente, factura.cliente
    assert_equal "05019005123499", factura.cliente_rtn
    assert_equal "Distribuidora del Norte, S.A.", factura.cliente_nombre

    otra = cobrar!(cliente_documento: "05019005123499").factura
    assert_equal cliente, otra.cliente
    assert_equal 1, con_tenant(@empresa) { Cliente.count }
  end

  test "documento del cliente con dígitos de más o letras: mensaje claro" do
    error = assert_raises(Ventas::Error) { cobrar!(cliente_documento: "12345") }
    assert_equal "El RTN lleva 14 dígitos y la identidad 13; se escribieron 5.", error.message
    assert_raises(Ventas::Error) { cobrar!(cliente_documento: "0801-ABC") }
  end

  test "doble clic: el mismo cobro con la serie vista devuelve la misma factura sin emitir otra" do
    primero = cobrar!(lineas: [ linea(:arroz, 2_000) ], serie_vista: 0, efectivo_recibido_centavos: 5_000)
    antes = conteos

    segundo = cobrar!(lineas: [ linea(:arroz, 2_000) ], serie_vista: 0, efectivo_recibido_centavos: 5_000)
    assert_predicate segundo, :repetida?
    assert_equal primero.factura, segundo.factura
    assert_equal primero.pago, segundo.pago
    assert_equal antes, conteos
    assert_equal 1, serie
  end

  test "doble clic con cliente: RTN, identidad y efectivo exacto también se reconocen como la misma venta" do
    rtn = cobrar!(serie_vista: 0, cliente_documento: "0501-9005-123499", cliente_nombre: "Cliente Uno, S.A.")
    assert_equal rtn.factura, cobrar!(serie_vista: 0, cliente_documento: "05019005123499", cliente_nombre: "").factura

    identidad = cobrar!(serie_vista: 1, cliente_documento: "0801199012345", cliente_nombre: " Ana  Martínez ")
    assert_equal identidad.factura, cobrar!(serie_vista: 1, cliente_documento: "0801-1990-12345", cliente_nombre: "Ana Martínez").factura

    exacto = cobrar!(serie_vista: 2)
    assert_equal exacto.factura, cobrar!(serie_vista: 2, efectivo_recibido_centavos: exacto.factura.total_centavos).factura
    assert_equal 3, serie
  end

  test "dos pestañas: el mismo carrito a otro cliente, con otro efectivo o con otra referencia no es un doble clic" do
    primero = cobrar!(serie_vista: 0, cliente_documento: "05019005123499", cliente_nombre: "Cliente Uno, S.A.",
                      efectivo_recibido_centavos: 5_000)
    antes = conteos

    otros = [
      { cliente_documento: "08019005000001", cliente_nombre: "Cliente Dos, S.A.", efectivo_recibido_centavos: 5_000 },
      { cliente_documento: "0801199012345", cliente_nombre: "Ana Martínez", efectivo_recibido_centavos: 5_000 },
      { cliente_documento: "", cliente_nombre: "", efectivo_recibido_centavos: 5_000 },
      { cliente_documento: "05019005123499", cliente_nombre: "", efectivo_recibido_centavos: 10_000 }
    ]
    otros.each do |datos|
      error = assert_raises(Ventas::Error, datos.inspect) { cobrar!(serie_vista: 0, **datos) }
      assert_match "Se registró otra venta en Caja 1", error.message
      assert_equal antes, conteos, datos.inspect
    end

    tarjeta = cobrar!(serie_vista: 1, forma: :tarjeta, referencia: "Voucher 1")
    error = assert_raises(Ventas::Error) { cobrar!(serie_vista: 1, forma: :tarjeta, referencia: "Voucher 2") }
    assert_match "Se registró otra venta", error.message
    assert_equal tarjeta.factura, cobrar!(serie_vista: 1, forma: :tarjeta, referencia: " Voucher 1 ").factura

    segundo = cobrar!(serie_vista: 2, cliente_documento: "08019005000001", cliente_nombre: "Cliente Dos, S.A.")
    refute_equal primero.factura, segundo.factura
    assert_equal "08019005000001", segundo.factura.cliente_rtn
  end

  test "otra venta distinta desde que se cargó la pantalla: se rechaza para revisarla; con la serie nueva cobra" do
    cobrar!(lineas: [ linea(:arroz) ], serie_vista: 0)

    error = assert_raises(Ventas::Error) { cobrar!(lineas: [ linea(:cerveza) ], serie_vista: 0) }
    assert_match "Se registró otra venta en Caja 1", error.message
    assert_equal 1, serie

    assert_equal "000-001-01-00000002", cobrar!(lineas: [ linea(:cerveza) ], serie_vista: 1).factura.numero
  end

  test "sin sesión abierta no se cobra" do
    con_tenant(@empresa) { @sesion.update!(cerrada_at: Time.current) }
    error = assert_raises(Facturacion::Error) { cobrar! }
    assert_match "no tiene una sesión abierta", error.message
  end

  test "CAI vencido: bloquea la venta y no queda nada" do
    sesion = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 0) }
    antes = conteos
    error = assert_raises(Facturacion::Error) do
      cobro(sesion, usuarios(:admin)).cobrar!(lineas: [ linea(:arroz) ], forma: :efectivo)
    end
    assert_match "su CAI venció", error.message
    assert_equal antes, conteos
  end

  test "aislamiento: pagos y clientes de otra empresa no se ven" do
    cobrar!(cliente_documento: "05019005123499", cliente_nombre: "Cliente principal")
    crear_documento!(sesion: sesiones_caja(:segunda_abierta), lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total, efectivo_recibido_centavos: 10_000 } ])
    con_tenant(empresas(:secundaria)) { Cliente.create!(nombre: "Cliente ajeno", rtn: "05019005123499") }

    assert_aislado(Pago, propia: @empresa, ajena: empresas(:secundaria))
    assert_aislado(Cliente, propia: @empresa, ajena: empresas(:secundaria))
  end

  test "un producto de otra empresa no se puede vender" do
    assert_raises(ArgumentError) { cobrar!(lineas: [ linea(:clavos) ]) }
  end
end
