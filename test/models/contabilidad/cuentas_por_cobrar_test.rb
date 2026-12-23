require "test_helper"

# Fase 6 de contabilidad: cuentas por cobrar (una por factura al crédito, creada por el barrido, y saldos iniciales),
# abonos de clientes, antigüedad y la verificación Clientes = auxiliar del cuadre.
class Contabilidad::CuentasPorCobrarTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper
  include ActiveSupport::Testing::TimeHelpers

  RTN = "08019005123499".freeze

  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa)
    entrada!(productos(:arroz), 20_000)
  end

  def en_tenant(&) = con_tenant(@empresa, &)
  def banco = @banco ||= en_tenant { CuentaBancaria.abrir!(banco: "BAC", numero: "1") }

  def venta_al_credito!(cantidad: 2_000)
    Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                  .cobrar!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: cantidad, descuento_centavos: 0 } ], forma: :credito,
                           cliente_documento: RTN, cliente_nombre: "Constructora del Norte").factura
  end

  def abonar!(cuenta, **atributos) = en_tenant { AbonoCliente.registrar!(cuenta_por_cobrar: cuenta, usuario: usuarios(:supervisor), **atributos) }
  def verificacion(clave) = en_tenant { Contabilidad::Conciliacion.new(PeriodoContable.de(@hoy)).verificaciones.find { |v| v.clave == clave } }

  test "el barrido crea la cuenta por cobrar de la factura al crédito una sola vez; Clientes cuadra con el auxiliar" do
    factura = venta_al_credito!
    barrer!(@empresa)
    barrer!(@empresa)
    cuenta = en_tenant { CuentaPorCobrar.sole }
    en_tenant do
      assert cuenta.origen_venta?
      assert_equal factura, cuenta.factura
      assert_equal 4_300, cuenta.saldo_centavos
      assert_equal "Constructora del Norte", cuenta.cliente_nombre
      assert_equal cuenta.fecha + 30, cuenta.vencimiento
    end
    assert_equal 4_300, saldo_enlace(@empresa, :clientes)
    assert verificacion(:clientes).ok?
  end

  test "abonos por caja (entrada a la gaveta, sin doble contabilización) y por banco; no pasan del saldo" do
    venta_al_credito!
    barrer!(@empresa)
    cuenta = en_tenant { CuentaPorCobrar.sole }
    caja = abonar!(cuenta, monto: "20.00", medio: "caja", tienda: tiendas(:centro), sesion_caja: @sesion)
    en_tenant { assert caja.movimiento_caja.tipo_entrada? }
    assert_equal [ [ "110101", 2_000, 0 ], [ "110201", 0, 2_000 ] ], asientos(partida_de(caja, "registro"))
    bancario = abonar!(cuenta, monto: "23.00", medio: "banco", cuenta_bancaria: banco)
    assert_equal [ [ "11010301", 2_300, 0 ], [ "110201", 0, 2_300 ] ], asientos(partida_de(bancario, "registro"))
    en_tenant { assert_equal 0, cuenta.reload.saldo_centavos }
    error = assert_raises(ActiveRecord::RecordInvalid) { abonar!(cuenta, monto: "1", medio: "banco", cuenta_bancaria: banco) }
    assert_match "pasa del saldo", error.message

    barrer!(@empresa)
    assert_not en_tenant { Partida.exists?(origen: caja.movimiento_caja) }
    assert_equal 0, saldo_enlace(@empresa, :clientes)
    assert verificacion(:clientes).ok?

    esperado = en_tenant { CierreSesion.find_by(sesion_id: @sesion.id).efectivo_esperado_calculado_centavos }
    en_tenant { @sesion.reload.cerrar!(efectivo_contado_centavos: esperado) }
    barrer!(@empresa)
    assert verificacion(:caja).ok?, verificacion(:caja).detalle.inspect
  end

  test "la nota de crédito al crédito y la anulación de la factura cambian el saldo; lo abonado queda a favor" do
    factura = venta_al_credito!(cantidad: 3_000)
    barrer!(@empresa)
    cuenta = en_tenant { CuentaPorCobrar.sole }
    nc = Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
    nota = nc.emitir!(cantidades: { nc.lineas.first.clave => 1_000 }, motivo: "Devolución", forma_pago: "credito")
    barrer!(@empresa)
    en_tenant { assert_equal 6_450 - 2_150, cuenta.reload.saldo_centavos }
    assert verificacion(:clientes).ok?

    abonar!(cuenta, monto: "10", medio: "banco", cuenta_bancaria: banco)
    Facturacion::Anulacion.new(factura: nota, usuario: usuarios(:supervisor)).anular!(motivo: "Error")
    Facturacion::Anulacion.new(factura: factura, usuario: usuarios(:supervisor)).anular!(motivo: "Error")
    barrer!(@empresa)
    en_tenant { assert_equal(-1_000, cuenta.reload.saldo_centavos, "abonado y anulada: a favor del cliente") }
    assert verificacion(:clientes).ok?
  end

  test "saldo inicial: Clientes contra Ajustes de apertura; se anula sin abonos" do
    cuenta = en_tenant do
      CuentaPorCobrar.registrar_apertura!(usuario: usuarios(:admin), cliente_nombre: "Ferretería Vieja", monto: "1,500.00",
                                          fecha: @empresa.contabilidad_desde - 20, tienda: tiendas(:centro))
    end
    partida = partida_de(cuenta, "registro")
    assert_equal @empresa.contabilidad_desde, partida.fecha
    assert_equal [ [ "110201", 150_000, 0 ], [ "310501", 0, 150_000 ] ], asientos(partida)
    assert verificacion(:clientes).ok?

    error = assert_raises(ActiveRecord::RecordInvalid) do
      en_tenant { CuentaPorCobrar.registrar_apertura!(usuario: usuarios(:admin), cliente_nombre: "X", monto: "1", fecha: @hoy) }
    end
    assert_match "anterior al inicio", error.message

    en_tenant do
      cuenta.anular!(motivo: "Ya había pagado", usuario: usuarios(:admin))
      assert_equal 0, cuenta.reload.saldo_centavos
      assert_raises(ActiveRecord::StatementInvalid) { CuentaPorCobrar.where(id: cuenta.id).update_all(monto_centavos: 1) }
      assert_raises(ActiveRecord::StatementInvalid) { CuentaPorCobrar.where(id: cuenta.id).delete_all }
    end
    assert_equal 0, saldo_enlace(@empresa, :clientes)
    assert verificacion(:clientes).ok?
  end

  test "el abono por caja no se anula; el de banco, con su espejo" do
    venta_al_credito!
    barrer!(@empresa)
    cuenta = en_tenant { CuentaPorCobrar.sole }
    caja = abonar!(cuenta, monto: "5", medio: "caja", tienda: tiendas(:centro))
    bancario = abonar!(cuenta, monto: "5", medio: "banco", cuenta_bancaria: banco)
    en_tenant do
      assert_raises(Contabilidad::Error) { caja.anular!(motivo: "No", usuario: usuarios(:admin)) }
      bancario.anular!(motivo: "Rebotó", usuario: usuarios(:admin))
      assert_equal 4_300 - 500, cuenta.reload.saldo_centavos
      assert_raises(ActiveRecord::StatementInvalid) { AbonoCliente.where(id: caja.id).delete_all }
    end
    assert_equal asientos(partida_de(bancario, "registro")).map { |c, d, h| [ c, h, d ] }.sort, asientos(partida_de(bancario, "anulacion"))
    assert verificacion(:clientes).ok?
  end

  test "una partida manual en Clientes descuadra el auxiliar" do
    venta_al_credito!
    barrer!(@empresa)
    contabilizar!(@empresa, [ [ "110201", 100, 0 ], [ "420103", 0, 100 ] ])
    assert verificacion(:clientes).error?
  end

  test "antigüedad por días desde la fecha" do
    venta_al_credito!
    barrer!(@empresa)
    en_tenant do
      cuentas = CuentaPorCobrar.vigentes.to_a
      travel_to(@hoy.in_time_zone(Reportes::Periodo::ZONA) + 40.days) do
        al = Reportes::Periodo.hoy
        antiguedad = Contabilidad::Antiguedad.new(cuentas, tramos: Contabilidad::Antiguedad::EDAD, tercero: ->(c) { c.cliente_nombre },
                                                           dias: ->(c) { (al - c.fecha).to_i }, saldo: ->(c) { c.saldo_centavos })
        assert_equal [ 0, 4_300, 0, 0 ], antiguedad.totales
      end
    end
  end

  test "aislamiento entre empresas" do
    venta_al_credito!
    barrer!(@empresa)
    abonar!(en_tenant { CuentaPorCobrar.sole }, monto: "1", medio: "banco", cuenta_bancaria: banco)
    ajena = empresas(:secundaria)
    activar_contabilidad!(ajena)
    con_tenant(ajena) do
      cuenta = CuentaPorCobrar.registrar_apertura!(usuario: usuarios(:cajero_segunda), cliente_nombre: "Ajeno", monto: "10",
                                                   fecha: ajena.contabilidad_desde - 1)
      AbonoCliente.registrar!(cuenta_por_cobrar: cuenta, usuario: usuarios(:cajero_segunda), monto: "1", medio: "banco",
                              cuenta_bancaria: CuentaBancaria.abrir!(banco: "Ficohsa", numero: "9"))
    end
    [ CuentaPorCobrar, AbonoCliente ].each { |modelo| assert_aislado(modelo, propia: @empresa, ajena: ajena) }
  end
end
