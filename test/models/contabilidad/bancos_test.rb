require "test_helper"

# Fase 4 de contabilidad: cuentas bancarias, movimientos bancarios (con su partida en la misma transacción) y
# conciliaciones; y las verificaciones de tarjetas por liquidar y bancos del cuadre.
class Contabilidad::BancosTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # Caja 1, Tienda Centro, fondo L 500
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa)
    entrada!(productos(:arroz), 20_000)
  end

  def en_tenant(&) = con_tenant(@empresa, &)
  def abrir!(**opciones) = en_tenant { CuentaBancaria.abrir!(banco: "Banco Atlántida", numero: "1100-22", **opciones) }

  def registrar!(cuenta, **atributos)
    en_tenant { MovimientoBancario.registrar!(cuenta_bancaria: cuenta, usuario: usuarios(:admin), fecha: @hoy, descripcion: "Prueba", **atributos) }
  end

  def cobrar!(forma:, **opciones)
    Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                  .cobrar!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 } ], forma: forma, **opciones).factura
  end

  def cuadre = en_tenant { Contabilidad::Conciliacion.new(PeriodoContable.de(@hoy)) }
  def verificacion(clave) = cuadre.verificaciones.find { |v| v.clave == clave }

  test "la primera cuenta usa Bancos - cuenta principal; la segunda crea su subcuenta; recibe transferencias mueve el enlace" do
    primera = abrir!
    segunda = en_tenant { CuentaBancaria.abrir!(banco: "BAC", numero: "7788", recibe_transferencias: true) }

    en_tenant do
      assert_equal "11010301", primera.cuenta_contable.codigo
      assert_equal "Bancos - Banco Atlántida 1100-22", primera.cuenta_contable.reload.nombre
      assert_equal "11010302", segunda.cuenta_contable.codigo
      assert segunda.recibe_transferencias?
      refute primera.recibe_transferencias?
    end

    factura = cobrar!(forma: :transferencia, referencia: "TR-1")
    barrer!(@empresa)
    assert_includes asientos(partida_de(factura, "emision")), [ "11010302", 4_300, 0 ]
    assert_equal 4_300, en_tenant { segunda.saldo_libros }
  end

  test "banco y número no se repiten" do
    abrir!
    error = assert_raises(ActiveRecord::RecordInvalid) { abrir! }
    assert_match "Número", error.message
  end

  test "depósito desde un turno abierto: salida de la gaveta y banco contra caja del turno; el barrido no la repite" do
    cuenta = abrir!
    cobrar!(forma: :efectivo, efectivo_recibido_centavos: 4_300)
    deposito = registrar!(cuenta, tipo: "deposito_caja", monto: "400.00", tienda: tiendas(:centro), sesion_caja: @sesion)

    en_tenant do
      assert deposito.movimiento_caja.tipo_salida?
      assert_equal 40_000, deposito.movimiento_caja.monto_centavos
      partida = deposito.partida
      assert partida.estado_contabilizada?
      assert_equal @sesion.id, partida.sesion_caja_id
    end
    assert_equal [ [ "110101", 0, 40_000 ], [ "11010301", 40_000, 0 ] ], asientos(partida_de(deposito, "registro"))

    barrer!(@empresa)
    assert_not en_tenant { Partida.exists?(origen: deposito.movimiento_caja) }, "el movimiento de caja del depósito no se contabiliza dos veces"

    esperado = en_tenant { CierreSesion.find_by(sesion_id: @sesion.id).efectivo_esperado_calculado_centavos }
    en_tenant { @sesion.reload.cerrar!(efectivo_contado_centavos: esperado) }
    barrer!(@empresa)
    assert verificacion(:caja).ok?, verificacion(:caja).detalle.inspect
  end

  test "el depósito no pasa del efectivo de la gaveta" do
    cuenta = abrir!
    error = assert_raises(ActiveRecord::RecordInvalid) do
      registrar!(cuenta, tipo: "deposito_caja", monto: "900", tienda: tiendas(:centro), sesion_caja: @sesion)
    end
    assert_match "efectivo", error.message
    assert_equal 0, en_tenant { MovimientoBancario.count }
  end

  test "depósito del efectivo de cierres anteriores: caja de la tienda sin turno" do
    cuenta = abrir!
    deposito = registrar!(cuenta, tipo: "deposito_caja", monto: "1,000", tienda: tiendas(:norte))
    en_tenant do
      assert_nil deposito.partida.sesion_caja_id
      assert_equal [ tiendas(:norte).id ], deposito.partida.lineas.map(&:tienda_id).uniq
    end
  end

  test "liquidación de tarjetas: neto al banco, comisión al gasto, contra tarjetas por liquidar; el cuadre lo ve" do
    cuenta = abrir!
    cobrar!(forma: :tarjeta, referencia: "VOUCHER-1")
    barrer!(@empresa)
    assert_equal 4_300, saldo_enlace(@empresa, :tarjetas_por_liquidar)
    assert verificacion(:tarjetas).ok?

    liquidacion = registrar!(cuenta, tipo: "liquidacion_tarjetas", monto: "41.50", comision: "1.50")
    assert_equal [ [ "11010301", 4_150, 0 ], [ "110202", 0, 4_300 ], [ "610115", 150, 0 ] ], asientos(partida_de(liquidacion, "registro"))
    assert_equal 0, saldo_enlace(@empresa, :tarjetas_por_liquidar)
    assert verificacion(:tarjetas).ok?

    contabilizar!(@empresa, [ [ "110202", 100, 0 ], [ "420103", 0, 100 ] ])
    assert verificacion(:tarjetas).aviso?, "una partida manual en tarjetas por liquidar se avisa"
  end

  test "cargo, abono y retiro con su contrapartida; sin contrapartida no se registra" do
    cuenta = abrir!
    intereses = en_tenant { CuentaContable.codigo!("620101") }
    otros = en_tenant { CuentaContable.codigo!("420103") }
    cargo = registrar!(cuenta, tipo: "cargo", monto: "25", cuenta_contrapartida: intereses)
    abono = registrar!(cuenta, tipo: "abono", monto: "10", cuenta_contrapartida: otros)
    assert_equal [ [ "11010301", 0, 2_500 ], [ "620101", 2_500, 0 ] ], asientos(partida_de(cargo, "registro"))
    assert_equal [ [ "11010301", 1_000, 0 ], [ "420103", 0, 1_000 ] ], asientos(partida_de(abono, "registro"))
    assert_equal(-1_500, en_tenant { cuenta.saldo_libros })

    error = assert_raises(ActiveRecord::RecordInvalid) { registrar!(cuenta, tipo: "retiro", monto: "5") }
    assert_match "Contrapartida", error.message
    error = assert_raises(ActiveRecord::RecordInvalid) { registrar!(cuenta, tipo: "abono", monto: "5", cuenta_contrapartida: cuenta.cuenta_contable) }
    assert_match "misma cuenta", error.message
  end

  test "registrado no se modifica ni se borra; anular contabiliza el espejo una sola vez" do
    cuenta = abrir!
    otros = en_tenant { CuentaContable.codigo!("420103") }
    abono = registrar!(cuenta, tipo: "abono", monto: "10", cuenta_contrapartida: otros)

    en_tenant do
      assert_raises(ActiveRecord::StatementInvalid) { MovimientoBancario.where(id: abono.id).update_all(monto_centavos: 1) }
      assert_raises(ActiveRecord::StatementInvalid) { MovimientoBancario.where(id: abono.id).delete_all }

      abono.anular!(motivo: "Duplicado", usuario: usuarios(:admin))
      assert abono.reload.anulado?
      espejo = abono.partida_de_anulacion
      assert_equal asientos(partida_de(abono, "registro")).map { |c, d, h| [ c, h, d ] }.sort, asientos(espejo)
      assert_equal 0, cuenta.saldo_libros
      error = assert_raises(Contabilidad::Error) { abono.anular!(motivo: "Otra vez", usuario: usuarios(:admin)) }
      assert_match "ya está anulado", error.message
    end
  end

  test "fecha antes del inicio o futura no se registra" do
    cuenta = abrir!
    otros = en_tenant { CuentaContable.codigo!("420103") }
    error = assert_raises(ActiveRecord::RecordInvalid) do
      registrar!(cuenta, tipo: "abono", monto: "10", cuenta_contrapartida: otros, fecha: @hoy + 1)
    end
    assert_match "futura", error.message
  end

  test "conciliación: lo no marcado queda en tránsito; cierra solo si cuadra; el cuadre del mes la pide" do
    cuenta = abrir!
    otros = en_tenant { CuentaContable.codigo!("420103") }
    deposito = registrar!(cuenta, tipo: "deposito_caja", monto: "1,000", tienda: tiendas(:centro))
    abono = registrar!(cuenta, tipo: "abono", monto: "50", cuenta_contrapartida: otros)
    fin = @hoy.end_of_month
    assert verificacion(:bancos).aviso?, "sin conciliación cerrada al fin del mes"

    en_tenant do
      conciliacion = ConciliacionBancaria.preparar(cuenta, fecha_corte: @hoy, saldo_estado_cuenta: "1,000.00", conciliados: [ deposito.id ])
      assert_equal 105_000, conciliacion.saldo_libros_centavos
      assert_equal 5_000, conciliacion.en_transito_centavos
      assert conciliacion.cuadra?
      assert_equal conciliacion, deposito.reload.conciliacion_bancaria

      mal = ConciliacionBancaria.preparar(cuenta, fecha_corte: @hoy, saldo_estado_cuenta: "999.00", conciliados: [ deposito.id ])
      assert_equal(-100, mal.diferencia_centavos)
      error = assert_raises(Contabilidad::Error) { mal.cerrar!(usuario: usuarios(:admin)) }
      assert_match "No cuadra", error.message

      final = ConciliacionBancaria.preparar(cuenta, fecha_corte: fin, saldo_estado_cuenta: "1,050.00", conciliados: [ deposito.id, abono.id ])
      final.cerrar!(usuario: usuarios(:admin))
      assert final.reload.cerrada?
      assert_raises(Contabilidad::Error) { ConciliacionBancaria.preparar(cuenta, fecha_corte: fin, saldo_estado_cuenta: "1") }
      assert_raises(Contabilidad::Error) { abono.anular!(motivo: "No", usuario: usuarios(:admin)) }
    end
    assert verificacion(:bancos).ok?
  end

  test "aislamiento entre empresas" do
    abrir!
    ajena = empresas(:secundaria)
    activar_contabilidad!(ajena)
    cuenta = con_tenant(ajena) { CuentaBancaria.abrir!(banco: "Ficohsa", numero: "1") }
    otros = con_tenant(ajena) { CuentaContable.codigo!("420103") }
    con_tenant(ajena) do
      movimiento = MovimientoBancario.registrar!(cuenta_bancaria: cuenta, usuario: usuarios(:cajero_segunda), fecha: @hoy, descripcion: "Ajena",
                                                tipo: "abono", monto: "5", cuenta_contrapartida: otros)
      ConciliacionBancaria.preparar(cuenta, fecha_corte: @hoy, saldo_estado_cuenta: "5", conciliados: [ movimiento.id ])
    end
    registrar!(en_tenant { CuentaBancaria.first }, tipo: "abono", monto: "5", cuenta_contrapartida: en_tenant { CuentaContable.codigo!("420103") })
    en_tenant { ConciliacionBancaria.preparar(CuentaBancaria.first, fecha_corte: @hoy, saldo_estado_cuenta: "5") }

    [ CuentaBancaria, MovimientoBancario, ConciliacionBancaria ].each { |modelo| assert_aislado(modelo, propia: @empresa, ajena: ajena) }
  end
end
