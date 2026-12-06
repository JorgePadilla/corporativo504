require "test_helper"

# Facturacion::Anulacion (Art. 41): documento ANULADO por invoicehn, número conservado, kardex `anulacion`.
class FiscalAnulacionTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
  end

  def emitir!(tipo: :factura, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000 } ], **opciones)
    Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).emitir!(tipo: tipo, lineas: lineas, **opciones)
  end

  def anular!(factura, usuario: usuarios(:supervisor), motivo: "Error en la cantidad")
    Facturacion::Anulacion.new(factura: factura, usuario: usuario).anular!(motivo: motivo)
  end

  def stock(producto, bodega = bodegas(:centro))
    con_tenant(@empresa) { Existencia.find_by(bodega: bodega, producto: producto)&.cantidad_milesimas.to_i }
  end

  def kardex(referencia) = con_tenant(@empresa) { MovimientoInventario.where(referencia: referencia).order(:id).to_a }

  def cliente_con_rtn!
    con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
  end

  test "anula la factura: forma ANULADA de invoicehn, conserva el número y devuelve el stock (+)" do
    factura = emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000 },
                                { producto: productos(:frijol), cantidad_milesimas: 1_500 } ])

    anulada = anular!(factura)

    con_tenant(@empresa) do
      assert_predicate anulada.reload, :anulada?
      assert_equal "000-001-01-00000001", anulada.numero
      assert_equal "Error en la cantidad", anulada.motivo_anulacion
      assert_in_delta Time.current, anulada.anulada_at, 5
      documento = anulada.documento_fiscal
      assert_predicate documento, :annulled?
      assert_equal "Error en la cantidad", documento.annulment_reason
      assert_equal Date.current, documento.annulled_at
      assert_equal factura.total_centavos, anulada.total_centavos, "los montos no cambian"
      assert_equal 2, anulada.items.count, "nada se borra"
    end
    assert_equal 2_000, stock(productos(:arroz))
    assert_equal 1_500, stock(productos(:frijol))
    movimientos = kardex(factura.numero)
    assert_equal %w[anulacion anulacion], movimientos.map(&:tipo)
    assert_equal [ 2_000, 1_500 ], movimientos.map(&:cantidad_milesimas)
    assert_equal [ usuarios(:supervisor).id ] * 2, movimientos.map(&:usuario_id)
    assert_equal [ 1_700, 2_000 ], movimientos.map(&:costo_unit_centavos)
    assert_equal 1, con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :factura) }, "el número sigue consumido"
  end

  test "anular una nota de crédito revierte la devolución con anulacion (−)" do
    cliente = cliente_con_rtn!
    factura = emitir!(cliente: cliente, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 3_000 } ])
    nota = Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
                                   .emitir!(cantidades: { "#{productos(:arroz).id}-2150" => 1_000 }, motivo: "Bolsa rota")
    assert_equal 1_000, stock(productos(:arroz))

    anular!(nota, motivo: "Nota emitida por error")

    con_tenant(@empresa) { assert_predicate nota.reload, :anulada? }
    assert_equal 0, stock(productos(:arroz))
    assert_equal [ [ "devolucion", 1_000 ], [ "anulacion", -1_000 ] ], kardex(nota.numero).map { |m| [ m.tipo, m.cantidad_milesimas ] }
  end

  test "una factura con notas de crédito emitidas no se anula hasta anular sus notas" do
    cliente = cliente_con_rtn!
    factura = emitir!(cliente: cliente)
    nota = Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
                                   .emitir!(cantidades: { "#{productos(:arroz).id}-2150" => 1_000 }, motivo: "Devolución")

    error = assert_raises(Facturacion::Error) { anular!(factura) }
    assert_match "tiene notas de crédito emitidas (#{nota.numero}): anúlelas primero", error.message
    con_tenant(@empresa) { assert_predicate factura.reload, :emitida? }

    anular!(nota)
    anular!(factura)
    con_tenant(@empresa) { assert_predicate factura.reload, :anulada? }
    assert_equal 2_000, stock(productos(:arroz)), "+1000 de la nota, −1000 al anularla, +2000 al anular la factura"
  end

  test "motivo obligatorio" do
    factura = emitir!
    assert_match "motivo", assert_raises(Facturacion::Error) { anular!(factura, motivo: "  ") }.message
    con_tenant(@empresa) { assert_predicate factura.reload, :emitida? }
    assert_empty kardex(factura.numero)
  end

  test "solo admin y supervisor: cajero y bodeguero no anulan" do
    factura = emitir!
    %i[cajero bodeguero].each do |rol|
      error = assert_raises(Facturacion::Error) { anular!(factura, usuario: usuarios(rol)) }
      assert_match "Solo un supervisor o un administrador", error.message
    end
    assert_raises(Facturacion::Error) { anular!(factura, usuario: usuarios(:cajero_segunda)) }
    con_tenant(@empresa) { assert_predicate factura.reload, :emitida? }

    anular!(factura, usuario: usuarios(:admin))
    con_tenant(@empresa) { assert_predicate factura.reload, :anulada? }
  end

  test "una anulada no se anula otra vez (ni devuelve stock dos veces)" do
    factura = emitir!
    anular!(factura)
    error = assert_raises(Facturacion::Error) { anular!(factura) }
    assert_match "ya está anulada", error.message
    assert_equal 2_000, stock(productos(:arroz))
  end

  test "se anula aunque el turno ya esté cerrado" do
    factura = emitir!
    con_tenant(@empresa) { @sesion.update_columns(cerrada_at: Time.current) }
    anular!(factura)
    con_tenant(@empresa) { assert_predicate factura.reload, :anulada? }
  end

  test "si el kardex falla no queda nada anulado" do
    factura = emitir!
    original = Inventario::Kardex.method(:registrar!)
    Inventario::Kardex.define_singleton_method(:registrar!) { |**| raise ActiveRecord::RecordInvalid, MovimientoInventario.new }
    begin
      assert_raises(Facturacion::Error) { anular!(factura) }
    ensure
      Inventario::Kardex.define_singleton_method(:registrar!, original)
    end
    con_tenant(@empresa) do
      factura.reload
      assert_predicate factura, :emitida?
      refute_predicate factura.documento_fiscal, :annulled?
    end
  end

  test "aislamiento: los movimientos de la anulación son de la empresa de la factura" do
    anular!(emitir!)
    ajena = Facturacion::Emision.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                                .emitir!(tipo: :factura, lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ])
    Facturacion::Anulacion.new(factura: ajena, usuario: usuarios(:dueno)).then do |anulacion|
      assert_raises(Facturacion::Error, "el dueño es cajero en la segunda") { anulacion.anular!(motivo: "x") }
    end
    con_tenant(empresas(:secundaria)) do
      Inventario::Kardex.registrar!(bodega: bodegas(:segunda), producto: productos(:clavos), tipo: :ajuste,
                                    cantidad_milesimas: 1_000, referencia: "ajuste", usuario: usuarios(:cajero_segunda))
    end
    assert_aislado MovimientoInventario, propia: @empresa, ajena: empresas(:secundaria)
  end
end
