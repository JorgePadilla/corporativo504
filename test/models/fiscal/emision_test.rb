require "test_helper"

# Facturacion::Emision: la costura que pos llama para cobrar (docs/CONTRATOS.md, "Costuras entre frentes").
class FiscalEmisionTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
  end

  def emision(sesion = @sesion, usuario = usuarios(:cajero)) = Facturacion::Emision.new(sesion_caja: sesion, usuario: usuario)

  def arroz(cantidad = 1_000, **extra) = { producto: productos(:arroz), cantidad_milesimas: cantidad, **extra }

  def cliente_con_rtn!
    con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
  end

  def serie(caja = cajas(:caja1), tipo = :factura)
    con_tenant(@empresa) { SerieDocumento.ultimo_numero(caja, tipo) }
  end

  test "emite la factura completa: número, CAI, tienda, sesión, usuario, documento e items" do
    factura = emision.emitir!(tipo: :factura, lineas: [ arroz(2_000), { producto: productos(:frijol), cantidad_milesimas: 1_500 } ])

    con_tenant(@empresa) do
      assert_predicate factura, :persisted?
      assert_equal "000-001-01-00000001", factura.numero
      assert_predicate factura, :factura?
      assert_predicate factura, :emitida?
      assert_equal cai_rangos(:caja1_factura), factura.cai_rango
      assert_equal tiendas(:centro), factura.tienda
      assert_equal @sesion, factura.sesion_caja
      assert_equal usuarios(:cajero), factura.usuario
      assert_equal "CONSUMIDOR FINAL", factura.cliente_nombre
      assert_equal 4_300 + 4_200, factura.total_centavos

      documento = factura.documento_fiscal
      assert_predicate documento, :prices_include_isv?
      assert_equal Date.current, documento.issue_date
      assert_equal factura.numero, documento.correlative.to_s
      documento.validate!(on: Date.current)

      items = factura.items.order(:id)
      assert_equal [ productos(:arroz), productos(:frijol) ], items.map(&:producto)
      assert_equal [ 2_000, 1_500 ], items.map(&:cantidad_milesimas)
      assert_equal [ 2_150, 2_800 ], items.map(&:precio_unit_centavos)
      assert_equal [ 4_300, 4_200 ], items.map(&:total_centavos)
      assert_equal [ 1_700, 2_000 ], items.map(&:costo_unit_centavos)
      assert_equal %w[g15 exento], items.map(&:tipo_isv)
    end
    assert_equal 1, serie
  end

  test "no crea pagos ni toca el kardex" do
    assert_no_difference -> { sin_tenant { Pago.count + MovimientoInventario.count + Existencia.count } } do
      emision.emitir!(tipo: :factura, lineas: [ arroz ])
    end
  end

  test "los correlativos siguen la serie de la caja sin huecos" do
    numeros = 3.times.map { emision.emitir!(tipo: :factura, lineas: [ arroz ]).numero }
    assert_equal %w[000-001-01-00000001 000-001-01-00000002 000-001-01-00000003], numeros
  end

  test "corre dentro de la transacción del llamador: si la venta se deshace, no queda factura ni número" do
    Factura.transaction do
      emision.emitir!(tipo: :factura, lineas: [ arroz ])
      raise ActiveRecord::Rollback
    end
    assert_equal 0, serie
    assert_equal 0, sin_tenant { Factura.count }
  end

  test "si la emisión falla dentro de la transacción del llamador, el llamador puede seguir" do
    Factura.transaction do
      assert_raises(Facturacion::Error) { emision.emitir!(tipo: :factura, lineas: [ arroz(1_000, descuento_centavos: 9_999) ]) }
      emision.emitir!(tipo: :factura, lineas: [ arroz ])
    end
    assert_equal 1, serie
    assert_equal [ "000-001-01-00000001" ], sin_tenant { Factura.pluck(:numero) }
  end

  test "sin sesión abierta no se factura" do
    con_tenant(@empresa) { @sesion.update_columns(cerrada_at: Time.current) }
    error = assert_raises(Facturacion::Error) { emision.emitir!(tipo: :factura, lineas: [ arroz ]) }
    assert_match "no tiene una sesión abierta", error.message
    assert_equal 0, serie
  end

  test "sin líneas no se factura" do
    error = assert_raises(Facturacion::Error) { emision.emitir!(tipo: :factura, lineas: []) }
    assert_match "no tiene productos", error.message
  end

  test "dinero y cantidades solo como Integer" do
    assert_raises(ArgumentError) { emision.emitir!(tipo: :factura, lineas: [ arroz(1.5) ]) }
    assert_raises(ArgumentError) { emision.emitir!(tipo: :factura, lineas: [ arroz(1_000, precio_unit_centavos: 21.5) ]) }
    assert_equal 0, serie
  end

  test "precio y descuento de la línea: el descuento reduce el total" do
    factura = emision.emitir!(tipo: :factura, lineas: [ arroz(2_000, precio_unit_centavos: 2_000, descuento_centavos: 500) ])
    assert_equal 3_500, factura.total_centavos
    con_tenant(@empresa) { assert_equal [ 500 ], factura.items.pluck(:descuento_centavos) }
  end

  test "un producto o un cliente de otra empresa se rechaza" do
    assert_raises(ArgumentError) { emision.emitir!(tipo: :factura, lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ]) }
    ajeno = con_tenant(empresas(:secundaria)) { Cliente.create!(nombre: "Ajeno", rtn: "05019005123400") }
    assert_raises(ArgumentError) { emision.emitir!(tipo: :factura, lineas: [ arroz ], cliente: ajeno) }
  end

  test "cliente con RTN: la factura lleva nombre y RTN y queda ligada al Cliente" do
    cliente = cliente_con_rtn!
    factura = emision.emitir!(tipo: :factura, lineas: [ arroz ], cliente: cliente)
    assert_equal cliente.id, factura.cliente_id
    assert_equal "Distribuidora del Norte, S.A.", factura.cliente_nombre
    assert_equal "05019005123499", factura.cliente_rtn
    assert_predicate factura.documento_fiscal.customer, :taxpayer?
  end

  test "cliente exonerado: todavía no disponible" do
    exonerado = con_tenant(@empresa) { Cliente.create!(nombre: "ONG", rtn: "08019000000001", tipo: :exonerado) }
    error = assert_raises(Facturacion::Error) { emision.emitir!(tipo: :factura, lineas: [ arroz ], cliente: exonerado) }
    assert_match "exonerados", error.message
  end

  test "nota de crédito con RTN: serie 06, referencia la factura y hereda el modo de precio" do
    cliente = cliente_con_rtn!
    factura = emision.emitir!(tipo: :factura, lineas: [ arroz(3_000) ], cliente: cliente)

    nota = emision(@sesion, usuarios(:supervisor)).emitir!(tipo: :nota_credito, lineas: [ arroz(1_000) ], cliente: cliente,
                                                           referencia: factura, motivo: "Devolución de 1 bolsa dañada")
    con_tenant(@empresa) do
      assert_predicate nota, :nota_credito?
      assert_equal "000-001-06-00000001", nota.numero
      assert_equal cai_rangos(:caja1_nota_credito), nota.cai_rango
      assert_equal factura, nota.factura_referencia
      assert_equal "Devolución de 1 bolsa dañada", nota.motivo
      assert_equal 2_150, nota.total_centavos, "positiva, como la factura"
      assert_equal usuarios(:supervisor), nota.usuario
      assert_equal factura.numero, nota.documento_fiscal.reference.correlative.to_s
      assert_predicate nota.documento_fiscal, :prices_include_isv?
    end
    assert_equal 1, serie(cajas(:caja1), :nota_credito)
    assert_equal 1, serie(cajas(:caja1), :factura)
  end

  test "nota de crédito: pide referencia, motivo y una factura emitida" do
    cliente = cliente_con_rtn!
    factura = emision.emitir!(tipo: :factura, lineas: [ arroz ], cliente: cliente)
    nota = ->(**opciones) { emision(@sesion, usuarios(:supervisor)).emitir!(tipo: :nota_credito, lineas: [ arroz ], cliente: cliente, **opciones) }

    assert_match "Indique la factura", assert_raises(Facturacion::Error) { nota.(motivo: "x") }.message
    assert_match "motivo", assert_raises(Facturacion::Error) { nota.(referencia: factura) }.message

    con_tenant(@empresa) { factura.update!(estado: :anulada, anulada_at: Time.current, motivo_anulacion: "Error") }
    assert_match "está anulada", assert_raises(Facturacion::Error) { nota.(referencia: factura, motivo: "x") }.message
    assert_equal 0, serie(cajas(:caja1), :nota_credito)
  end

  test "nota de crédito a un RTN distinto del de la factura se rechaza" do
    factura = emision.emitir!(tipo: :factura, lineas: [ arroz ], cliente: cliente_con_rtn!)
    otro = con_tenant(@empresa) { Cliente.create!(nombre: "Otro, S.A.", rtn: "08019000000002") }
    error = assert_raises(Facturacion::Error) do
      emision(@sesion, usuarios(:supervisor)).emitir!(tipo: :nota_credito, lineas: [ arroz ], cliente: otro, referencia: factura, motivo: "x")
    end
    assert_match "no es el de", error.message
  end

  test "aislamiento: cada empresa ve solo sus facturas, aunque tengan el mismo número" do
    emision.emitir!(tipo: :factura, lineas: [ arroz ])
    emision(sesiones_caja(:segunda_abierta), usuarios(:cajero_segunda))
      .emitir!(tipo: :factura, lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ])

    assert_aislado Factura, propia: @empresa, ajena: empresas(:secundaria)
    assert_aislado FacturaItem, propia: @empresa, ajena: empresas(:secundaria)
    assert_aislado SerieDocumento, propia: empresas(:secundaria), ajena: @empresa
    assert_equal 2, sin_tenant { Factura.where(numero: "000-001-01-00000001").count }
  end
end
