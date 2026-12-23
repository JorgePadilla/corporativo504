require "test_helper"

# Fase 5 de contabilidad: documentos de proveedores (gastos y facturas de compra con ISV), pagos, cuentas por pagar,
# Libro de Compras y borrador del ISV; y las verificaciones de proveedores y compras por facturar del cuadre.
class Contabilidad::ProveedoresTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper
  include ActiveSupport::Testing::TimeHelpers

  CAI = "A1B2C3-D4E5F6-A1B2C3-D4E5F6-A1B2C3-01".freeze
  RTN = "08019001234567".freeze

  setup do
    @empresa = empresas(:principal)
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa)
  end

  def en_tenant(&) = con_tenant(@empresa, &)
  def categoria(codigo) = en_tenant { CategoriaGasto.find_by!(codigo: codigo) }
  def banco = @banco ||= en_tenant { CuentaBancaria.abrir!(banco: "Banco Atlántida", numero: "1100") }

  def documento!(compras: [], pago: { medio: "banco", cuenta_bancaria: banco }, **atributos)
    datos = { tipo: "gasto", comprobante: "factura_cai", proveedor_nombre: "ENEE", rtn: RTN, cai: CAI, numero: "000-001-01-00000123",
              fecha_documento: @hoy, categoria_gasto: categoria("luz"), subtotal_g15: "1,000.00", isv15: "150.00",
              condicion: "contado" }.merge(atributos)
    en_tenant { DocumentoProveedor.registrar!(datos, usuario: usuarios(:admin), compras: compras, pago: pago) }
  end

  def compra!(costo: "18", cantidad: "10")
    en_tenant do
      compra = Inventario::Compra.new(bodegas: Bodega.all, usuario: usuarios(:bodeguero), bodega_id: bodegas(:centro).id, proveedor: "Distribuidora",
                                      referencia: "F-100", lineas: [ { producto_id: productos(:arroz).id, cantidad: cantidad, costo: costo } ])
      assert compra.guardar, compra.errors.full_messages.to_sentence
      Compra.last
    end
  end

  def verificacion(clave) = en_tenant { Contabilidad::Conciliacion.new(PeriodoContable.de(@hoy)).verificaciones.find { |v| v.clave == clave } }

  test "gasto con CAI al contado: gasto + crédito fiscal contra proveedores, y el pago por banco" do
    documento = documento!
    assert_equal [ [ "110401", 15_000, 0 ], [ "210101", 0, 115_000 ], [ "610104", 100_000, 0 ] ], asientos(partida_de(documento, "registro"))
    pago = en_tenant { documento.pagos.sole }
    assert_equal [ [ "11010301", 0, 115_000 ], [ "210101", 115_000, 0 ] ], asientos(partida_de(pago, "registro"))
    en_tenant { assert_equal 0, documento.saldo_centavos }
    assert verificacion(:proveedores).ok?
  end

  test "un recibo sin CAI no lleva ISV ni da crédito fiscal: todo va al gasto" do
    documento = documento!(comprobante: "recibo", rtn: nil, cai: nil, numero: nil, subtotal_g15: "", isv15: "", subtotal_exento: "800", condicion: "credito", pago: nil)
    assert_equal [ [ "210101", 0, 80_000 ], [ "610104", 80_000, 0 ] ], asientos(partida_de(documento, "registro"))
    error = assert_raises(ActiveRecord::RecordInvalid) { documento!(comprobante: "recibo", rtn: nil, cai: nil, numero: "R-1") }
    assert_match "ISV 15 % solo va en una factura con CAI", error.message
  end

  test "la factura con CAI pide RTN, CAI y número válidos, ISV de la tasa, y no se registra dos veces" do
    error = assert_raises(ActiveRecord::RecordInvalid) { documento!(cai: "123", numero: "55") }
    assert_match "CAI no es válido", error.message
    assert_match "Número no es válido", error.message
    error = assert_raises(ActiveRecord::RecordInvalid) { documento!(isv15: "120.00") }
    assert_match "no corresponde al 15 %", error.message
    documento!
    error = assert_raises(ActiveRecord::RecordInvalid) { documento! }
    assert_match "ya está registrado", error.message
  end

  test "factura de compra: compras por facturar + crédito fiscal + diferencia a valuación, contra proveedores; el cuadre cuadra" do
    compra = compra! # 10 × L 18 = L 180 al kardex contra compras por facturar
    barrer!(@empresa)
    assert verificacion(:compras_por_facturar).ok?
    assert_equal(-18_000, saldo_enlace(@empresa, :compras_por_facturar))

    documento = documento!(tipo: "compra_inventario", categoria_gasto: nil, proveedor_nombre: "Distribuidora", subtotal_g15: "182.00", isv15: "27.30",
                           compras: [ compra.id ], condicion: "credito", pago: nil)
    assert_equal [ [ "110401", 2_730, 0 ], [ "210101", 0, 20_930 ], [ "210201", 18_000, 0 ], [ "510102", 200, 0 ] ],
                 asientos(partida_de(documento, "registro"))
    assert_equal 0, saldo_enlace(@empresa, :compras_por_facturar)
    assert verificacion(:compras_por_facturar).ok?
    assert verificacion(:proveedores).ok?

    error = assert_raises(Contabilidad::Error) do
      documento!(tipo: "compra_inventario", categoria_gasto: nil, numero: "000-001-01-00000999", compras: [ compra.id ], condicion: "credito", pago: nil)
    end
    assert_match "ya tiene factura", error.message
  end

  test "la factura de compra contabiliza la compra si el barrido aún no pasó" do
    compra = compra!
    documento = documento!(tipo: "compra_inventario", categoria_gasto: nil, subtotal_g15: "180", isv15: "27", compras: [ compra.id ], condicion: "credito", pago: nil)
    assert partida_de(compra, "recepcion").estado_contabilizada?
    assert_equal 18_000, en_tenant { documento.enlaces_compra.sole.valor_centavos }
    barrer!(@empresa)
    assert verificacion(:compras_por_facturar).ok?
  end

  test "crédito: pagos parciales por banco, caja del turno y caja chica; ninguno pasa del saldo" do
    caja_chica!(tiendas(:centro), fondo: 50_000)
    barrer!(@empresa)
    documento = documento!(condicion: "credito", pago: nil, tienda: tiendas(:centro))
    en_tenant do
      PagoProveedor.registrar!(documento: documento, usuario: usuarios(:admin), monto: "500", medio: "banco", cuenta_bancaria: banco)
      PagoProveedor.registrar!(documento: documento, usuario: usuarios(:admin), monto: "100", medio: "caja", tienda: tiendas(:centro),
                               sesion_caja: sesiones_caja(:abierta))
      chica = PagoProveedor.registrar!(documento: documento, usuario: usuarios(:admin), monto: "50", medio: "caja_chica", tienda: tiendas(:centro))
      assert chica.movimiento_caja_chica.tipo_gasto?
      assert_equal 50_000, documento.reload.saldo_centavos
      error = assert_raises(ActiveRecord::RecordInvalid) do
        PagoProveedor.registrar!(documento: documento, usuario: usuarios(:admin), monto: "600", medio: "banco", cuenta_bancaria: banco)
      end
      assert_match "pasa del saldo", error.message
    end
    barrer!(@empresa)
    en_tenant do
      assert_not Partida.exists?(origen_type: "MovimientoCaja", evento: "registro"), "la salida de la gaveta la contabiliza el pago"
      assert_not Partida.exists?(origen: PagoProveedor.find_by(medio: "caja_chica").movimiento_caja_chica), "el gasto de caja chica lo contabiliza el pago"
    end
    assert verificacion(:proveedores).ok?
    assert verificacion(:caja_chica).ok?
  end

  test "anular: solo sin pagos; el documento y el pago por banco tienen su espejo; las compras quedan libres" do
    compra = compra!
    documento = documento!(tipo: "compra_inventario", categoria_gasto: nil, subtotal_g15: "180", isv15: "27", compras: [ compra.id ])
    pago = en_tenant { documento.pagos.sole }
    en_tenant do
      error = assert_raises(Contabilidad::Error) { documento.anular!(motivo: "Error", usuario: usuarios(:admin)) }
      assert_match "tiene pagos", error.message
      pago.anular!(motivo: "Cheque rebotado", usuario: usuarios(:admin))
      documento.anular!(motivo: "Factura equivocada", usuario: usuarios(:admin))
      assert documento.reload.anulado?
      assert_equal 0, documento.saldo_centavos
      assert_empty DocumentoProveedorCompra.vigentes.where(compra_id: compra.id)
      assert_raises(ActiveRecord::StatementInvalid) { DocumentoProveedor.where(id: documento.id).update_all(total_centavos: 1) }
      assert_raises(ActiveRecord::StatementInvalid) { PagoProveedor.where(id: pago.id).delete_all }
    end
    assert_equal asientos(partida_de(documento, "registro")).map { |c, d, h| [ c, h, d ] }.sort, asientos(partida_de(documento, "anulacion"))
    assert_equal 0, saldo_enlace(@empresa, :proveedores)
    assert verificacion(:proveedores).ok?
    assert verificacion(:compras_por_facturar).ok?
    documento!(tipo: "compra_inventario", categoria_gasto: nil, subtotal_g15: "180", isv15: "27", compras: [ compra.id ], condicion: "credito", pago: nil)
  end

  test "el pago en efectivo no se anula" do
    documento = documento!(condicion: "credito", pago: nil, tienda: tiendas(:centro))
    pago = en_tenant { PagoProveedor.registrar!(documento: documento, usuario: usuarios(:admin), monto: "10", medio: "caja", tienda: tiendas(:centro)) }
    error = assert_raises(Contabilidad::Error) { en_tenant { pago.anular!(motivo: "No", usuario: usuarios(:admin)) } }
    assert_match "Solo se anula un pago por banco", error.message
  end

  test "saldo inicial: se debía antes del inicio, contra ajustes de apertura" do
    documento = documento!(de_apertura: true, fecha_documento: @empresa.contabilidad_desde - 5, condicion: "credito", pago: nil)
    partida = partida_de(documento, "registro")
    assert_equal @empresa.contabilidad_desde, partida.fecha
    assert_equal [ [ "210101", 0, 115_000 ], [ "310501", 115_000, 0 ] ], asientos(partida)
    assert_equal 0, en_tenant { documento.credito_fiscal_centavos }, "el saldo inicial no da crédito fiscal este mes"
    error = assert_raises(ActiveRecord::RecordInvalid) { documento!(fecha_documento: @empresa.contabilidad_desde - 1, numero: "000-001-01-00000777") }
    assert_match "saldo inicial", error.message
  end

  test "un asiento manual en proveedores descuadra el auxiliar" do
    documento!(condicion: "credito", pago: nil)
    contabilizar!(@empresa, [ [ "610199", 100, 0 ], [ "210101", 0, 100 ] ])
    assert verificacion(:proveedores).error?
  end

  test "borrador del ISV: débito de las ventas − crédito de las facturas con CAI − saldo a favor anterior" do
    entrada!(productos(:arroz), 10_000)
    Ventas::Cobrar.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
                  .cobrar!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 } ], forma: :efectivo)
    documento!
    documento!(comprobante: "recibo", rtn: nil, cai: nil, numero: nil, subtotal_g15: "", isv15: "", subtotal_exento: "100")
    en_tenant do
      borrador = Contabilidad::BorradorIsv.new(@empresa, @hoy)
      assert_equal 561, borrador.debito_15
      assert_equal 15_000, borrador.credito
      assert_equal 561 - 15_000, borrador.resultado
      assert_equal 15_000 - 561, borrador.saldo_a_favor
      error = assert_raises(Contabilidad::Error) { borrador.presentar!(usuario: usuarios(:admin)) }
      assert_match "aún no termina", error.message
    end

    travel_to(@hoy.next_month.beginning_of_month.in_time_zone(Reportes::Periodo::ZONA) + 10.hours) do
      en_tenant do
        anterior = Contabilidad::BorradorIsv.new(@empresa, @hoy)
        declaracion = anterior.presentar!(usuario: usuarios(:admin))
        assert_equal 15_000 - 561, declaracion.saldo_a_favor_centavos
        assert_raises(Contabilidad::Error) { anterior.presentar!(usuario: usuarios(:admin)) }
        assert_raises(ActiveRecord::StatementInvalid) { DeclaracionIsv.where(id: declaracion.id).update_all(resultado_centavos: 0) }
        siguiente = Contabilidad::BorradorIsv.new(@empresa, Reportes::Periodo.hoy)
        assert_equal 15_000 - 561, siguiente.saldo_favor_anterior
        assert_equal(-(15_000 - 561), siguiente.resultado)
      end
    end
  end

  test "antigüedad de cuentas por pagar por vencimiento" do
    documento!(condicion: "credito", pago: nil, fecha_vencimiento: @hoy + 10)
    documento!(condicion: "credito", pago: nil, numero: "000-001-01-00000124", proveedor_nombre: "SANAA", fecha_documento: @hoy,
               fecha_vencimiento: @hoy)
    en_tenant do
      documentos = DocumentoProveedor.vigentes.to_a
      travel_to(@hoy.in_time_zone(Reportes::Periodo::ZONA) + 45.days) do
        al = Reportes::Periodo.hoy
        antiguedad = Contabilidad::Antiguedad.new(documentos, tramos: Contabilidad::Antiguedad::VENCIDOS, tercero: ->(d) { d.proveedor_nombre },
                                                              dias: ->(d) { (al - d.vencimiento).to_i }, saldo: ->(d) { d.saldo_centavos })
        assert_equal 230_000, antiguedad.total
        assert_equal [ 0, 0, 230_000, 0, 0 ], antiguedad.totales
      end
    end
  end

  test "aislamiento entre empresas" do
    documento!
    ajena = empresas(:secundaria)
    activar_contabilidad!(ajena)
    con_tenant(ajena) do
      cuenta = CuentaBancaria.abrir!(banco: "Ficohsa", numero: "1")
      DocumentoProveedor.registrar!({ tipo: "gasto", comprobante: "recibo", proveedor_nombre: "Ajeno", fecha_documento: @hoy,
                                      categoria_gasto: CategoriaGasto.find_by!(codigo: "agua"), subtotal_exento: "10", condicion: "contado" },
                                    usuario: usuarios(:cajero_segunda), pago: { medio: "banco", cuenta_bancaria: cuenta })
      compra = Inventario::Compra.new(bodegas: Bodega.all, usuario: usuarios(:cajero_segunda), bodega_id: bodegas(:segunda).id, proveedor: "X",
                                      lineas: [ { producto_id: productos(:clavos).id, cantidad: "1", costo: "1" } ])
      assert compra.guardar, compra.errors.full_messages.to_sentence
      DocumentoProveedorCompra.create!(documento_proveedor: DocumentoProveedor.first, compra: Compra.last, valor_centavos: 0)
    end
    compra = compra!
    en_tenant { DocumentoProveedorCompra.create!(documento_proveedor: DocumentoProveedor.first, compra: compra, valor_centavos: 0) }
    [ DocumentoProveedor, PagoProveedor, DocumentoProveedorCompra ].each { |modelo| assert_aislado(modelo, propia: @empresa, ajena: ajena) }
  end
end
