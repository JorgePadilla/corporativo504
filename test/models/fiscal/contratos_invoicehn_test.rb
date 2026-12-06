require "test_helper"
require "invoicehn/test_support/contracts"

# Los contratos de invoicehn (Invoicehn::TestSupport) contra las tablas reales: el store, la serie y el libro
# de Facturacion:: con la empresa principal y la sesión abierta de la Caja 1 (identificador 000-001-01,
# CAI de facturas 1..5000 y de notas de crédito 1..500).
module ContratosInvoicehn
  def contract_empresa = empresas(:principal)
  def contract_contexto = Facturacion::Contexto.new(sesion_caja: sesiones_caja(:abierta))

  def contract_store = Facturacion::InvoicehnStore.new(empresa: contract_empresa, contexto: contract_contexto)
  def contract_sequence = Facturacion::InvoicehnSequence.new(empresa: contract_empresa)
  def contract_ledger = Facturacion::InvoicehnLedger.new
end

class InvoicehnStoreContratoTest < ActiveSupport::TestCase
  include ContratosInvoicehn
  include Invoicehn::TestSupport::StoreContract

  test "la nota de crédito del contrato sí corre (hay CAI 06 para la Caja 1)" do
    assert contract_store.active_authorization("000-001-06", next_sequence: nil, on: Date.current)
  end

  test "find devuelve el documento con precios con ISV incluido tal como se guardó" do
    store = contract_store
    auth = store.active_authorization("000-001-01", next_sequence: 1, on: Date.current)
    documento = contract_sample_document(authorization: auth, prices_include_isv: true)
    store.save_document(documento)

    factura = con_tenant(contract_empresa) { Factura.find_by!(numero: documento.correlative.to_s) }
    assert_equal documento.to_h, factura.documento
    assert_equal cai_rangos(:caja1_factura).id, factura.cai_rango_id
    assert_equal 10_000, factura.total_centavos
    assert_equal 1, con_tenant(contract_empresa) { factura.items.count }
    assert_nil factura.cliente_id, "el adquirente del contrato no es un Cliente del catálogo"
  end

  test "active_authorization: vencida, agotada e inactiva no cuentan" do
    store = contract_store
    assert_nil store.active_authorization("000-001-01", next_sequence: 5_001, on: Date.current), "agotada"
    assert_nil store.active_authorization("001-001-01", next_sequence: 1, on: Date.current), "Caja Norte: vencida"
    assert_equal 1, store.authorizations_for("001-001-01").size, "las vencidas sí se listan"
    con_tenant(contract_empresa) { cai_rangos(:caja1_factura).update!(activo: false) }
    assert_nil store.active_authorization("000-001-01", next_sequence: 1, on: Date.current), "dada de baja"
    assert_empty store.authorizations_for("999-001-01"), "identificador sin caja"
  end

  test "el store de una empresa no ve los documentos de otra con el mismo número" do
    principal = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
                                    .emitir!(tipo: :factura, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    segunda = Facturacion::Emision.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                                  .emitir!(tipo: :factura, lineas: [ { producto: productos(:clavos), cantidad_milesimas: 2_000 } ])
    assert_equal principal.numero, segunda.numero, "las dos empresas tienen su 000-001-01-00000001"

    store = contract_store
    assert_equal "Arroz Progreso 1 lb", store.find(principal.numero).line_items.first.description
    store.delete_document(store.find(principal.numero))
    refute store.exists?(principal.numero)
    assert_raises(Invoicehn::DocumentNotFound) { store.find(principal.numero) }
    assert sin_tenant { Factura.exists?(segunda.id) }, "borrar en una empresa no toca la otra"
  end
end

class InvoicehnSequenceContratoTest < ActiveSupport::TestCase
  include ContratosInvoicehn
  include Invoicehn::TestSupport::SequenceContract

  test "cada caja y tipo lleva su serie; la serie se crea al primer número" do
    serie = contract_sequence
    assert_equal 0, serie.issued_count("000-002-01")
    refute con_tenant(contract_empresa) { SerieDocumento.exists?(caja: cajas(:caja2)) }

    assert_equal "000-002-01-00000001", serie.allocate("000-002-01") { |c| c.to_s }
    assert_equal 1, serie.issued_count("000-002-01")
    assert_equal 0, serie.issued_count("000-001-01"), "la Caja 1 no avanza"
    assert_equal 1, con_tenant(contract_empresa) { SerieDocumento.find_by!(caja: cajas(:caja2), tipo_documento: :factura).ultimo_numero }
  end

  test "la serie de otra empresa no se toca" do
    Facturacion::InvoicehnSequence.new(empresa: empresas(:secundaria)).allocate("000-001-01") { |c| c }
    assert_equal 0, contract_sequence.issued_count("000-001-01")
    assert_equal 1, Facturacion::InvoicehnSequence.new(empresa: empresas(:secundaria)).issued_count("000-001-01")
  end

  test "un identificador sin caja en la empresa se rechaza" do
    assert_raises(Invoicehn::NoAuthorization) { contract_sequence.allocate("999-001-01") { |c| c } }
  end
end

class InvoicehnLedgerContratoTest < ActiveSupport::TestCase
  include ContratosInvoicehn
  include Invoicehn::TestSupport::LedgerContract

  test "el libro no escribe nada" do
    assert_no_difference -> { sin_tenant { Factura.count + MovimientoInventario.count } } do
      contract_ledger.record(contract_ledger_document, event: :emision)
    end
  end
end

class InvoicehnIssuanceContratoTest < ActiveSupport::TestCase
  include ContratosInvoicehn
  include Invoicehn::TestSupport::IssuanceContract
end
