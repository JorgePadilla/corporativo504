require "test_helper"

# Fase 1 del módulo de contabilidad: catálogo, partidas que cuadran, reversión y libros (Diario, Mayor, Balanza).
class Contabilidad::LibroMayorTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa, desde: @hoy.beginning_of_month.prev_month)
  end

  def en_tenant(&) = con_tenant(@empresa, &)

  test "la activación instala el catálogo en árbol, los enlaces, las categorías y los meses hasta hoy; repetirla no duplica" do
    en_tenant do
      caja = CuentaContable.codigo!("110101")
      assert_equal [ "1101", "11", "1" ], [ caja.padre, caja.padre.padre, caja.padre.padre.padre ].map(&:codigo)
      assert_equal 4, caja.nivel
      assert caja.sistema? && caja.acepta_movimiento? && caja.naturaleza_deudora?
      refute CuentaContable.codigo!("1101").acepta_movimiento?
      assert CuentaContable.codigo!("120201").naturaleza_acreedora?, "la depreciación acumulada es contracuenta"
      assert CuentaContable.codigo!("410106").naturaleza_deudora?, "devoluciones sobre ventas resta de los ingresos"
      assert_equal "210301", CuentaEnlace.cuenta!(:isv_15).codigo
      assert_equal "610104", CategoriaGasto.find_by!(codigo: "luz").cuenta_contable.codigo
      assert_equal MovimientoCajaChica::CATEGORIAS.sort, (MovimientoCajaChica::CATEGORIAS & CategoriaGasto.pluck(:codigo)).sort
      assert_equal [ @hoy.prev_month.month, @hoy.month ], PeriodoContable.en_orden.pluck(:mes)

      conteos = [ CuentaContable.count, CuentaEnlace.count, CategoriaGasto.count, PeriodoContable.count ]
      Contabilidad::Activacion.new(@empresa).ejecutar!
      assert_equal conteos, [ CuentaContable.count, CuentaEnlace.count, CategoriaGasto.count, PeriodoContable.count ]
    end
  end

  test "una cuenta nueva cuelga de su grupo; no cuelga de una de movimiento ni cambia de tipo" do
    en_tenant do
      nueva = CuentaContable.create!(codigo: "610120", nombre: "Seguridad privada")
      assert_equal "6101", nueva.padre.codigo
      assert nueva.tipo_gasto? && nueva.naturaleza_deudora?

      bajo_movimiento = CuentaContable.new(codigo: "61010101", nombre: "Sueldos de bodega")
      refute bajo_movimiento.valid?
      assert_match "de movimiento", bajo_movimiento.errors[:codigo].join
    end
  end

  test "contabiliza una partida que cuadra; en cero o descuadrada no" do
    partida = contabilizar!(@empresa, [ [ "110101", 50_000, 0 ], [ "310101", 0, 50_000 ] ], concepto: "Aporte de capital")
    en_tenant do
      assert partida.estado_contabilizada?
      assert_equal [ 50_000, 50_000 ], [ partida.total_debe, partida.total_haber ]
      assert_nil partida.numero, "el número se asigna al cerrar el mes"
      assert_match "Provisional", partida.numero_visible
      assert partida.huella.present?
    end

    error = assert_raises(Contabilidad::Descuadre) { contabilizar!(@empresa, [ [ "110101", 100, 0 ], [ "310101", 0, 99 ] ]) }
    assert_match "no cuadra", error.message
    assert_raises(Contabilidad::Descuadre) { contabilizar!(@empresa, [ [ "110101", 0, 0 ], [ "310101", 0, 0 ] ]) }
  end

  test "una línea en cero se omite y un monto negativo pasa al otro lado" do
    partida = contabilizar!(@empresa, [ [ :caja, 1_000, 0 ], [ "610199", 0, 0 ], [ "310101", -1_000, 0 ] ])
    en_tenant do
      assert_equal [ [ "110101", 1_000, 0 ], [ "310101", 0, 1_000 ] ],
                   partida.lineas.map { |l| [ l.cuenta_contable.codigo, l.debe_centavos, l.haber_centavos ] }
    end
  end

  test "una cuenta de grupo, inexistente o un enlace que falta no se contabilizan" do
    assert_raises(ActiveRecord::RecordInvalid) { contabilizar!(@empresa, [ [ "1101", 100, 0 ], [ "310101", 0, 100 ] ]) }
    assert_raises(Contabilidad::Error) { contabilizar!(@empresa, [ [ "999999", 100, 0 ], [ "310101", 0, 100 ] ]) }
    en_tenant { CuentaEnlace.where(clave: "caja").delete_all }
    error = assert_raises(Contabilidad::Error) { contabilizar!(@empresa, [ [ :caja, 100, 0 ], [ "310101", 0, 100 ] ]) }
    assert_match "caja", error.message
  end

  test "con origen y evento no se contabiliza dos veces" do
    origen = sesiones_caja(:abierta)
    primera = contabilizar!(@empresa, [ [ :caja, 100, 0 ], [ :otros_ingresos, 0, 100 ] ], tipo: "automatica", origen:, evento: "prueba")
    segunda = contabilizar!(@empresa, [ [ :caja, 100, 0 ], [ :otros_ingresos, 0, 100 ] ], tipo: "automatica", origen:, evento: "prueba")
    assert_equal primera, segunda
    assert_equal 1, en_tenant { Partida.where(origen:, evento: "prueba").count }
  end

  test "en un mes cerrado la partida va al día 1 del siguiente mes abierto, marcada extemporánea" do
    anterior = @hoy.beginning_of_month.prev_month
    en_tenant { PeriodoContable.de(anterior).update!(estado: "cerrado", cerrado_at: Time.current) }

    partida = contabilizar!(@empresa, [ [ :caja, 100, 0 ], [ "310101", 0, 100 ] ], fecha: anterior + 4)
    assert_equal @hoy.beginning_of_month, partida.fecha
    assert_equal anterior + 4, partida.fecha_origen
    assert_match "extemporánea", partida.concepto
  end

  test "antes de la fecha de inicio o con la contabilidad pausada no se contabiliza" do
    assert_raises(ActiveRecord::RecordInvalid) do
      contabilizar!(@empresa, [ [ :caja, 100, 0 ], [ "310101", 0, 100 ] ], fecha: @empresa.contabilidad_desde - 1)
    end
    @empresa.update!(contabilidad_pausada_at: Time.current)
    assert_raises(Contabilidad::Error) { contabilizar!(@empresa, [ [ :caja, 100, 0 ], [ "310101", 0, 100 ] ]) }
  end

  test "la reversión cambia debe y haber, se hace una sola vez y una reversión no se revierte" do
    original = contabilizar!(@empresa, [ [ "110101", 7_500, 0 ], [ "420103", 0, 7_500 ] ])
    en_tenant do
      reversion = Contabilidad::Reversion.revertir!(original, motivo: "Cuenta equivocada", usuario: usuarios(:admin))
      assert reversion.tipo_reversion?
      assert_equal original, reversion.revierte_partida
      assert_equal [ [ "110101", 0, 7_500 ], [ "420103", 7_500, 0 ] ],
                   reversion.lineas.map { |l| [ l.cuenta_contable.codigo, l.debe_centavos, l.haber_centavos ] }
      assert_raises(Contabilidad::Error) { Contabilidad::Reversion.revertir!(original.reload, motivo: "Otra vez") }
      assert_raises(Contabilidad::Error) { Contabilidad::Reversion.revertir!(reversion, motivo: "Reversa") }
      assert_equal 0, Contabilidad::Saldos.new(desde: @hoy.beginning_of_month, hasta: @hoy).saldo(CuentaContable.codigo!("110101"))
      assert_raises(Contabilidad::Error) { Contabilidad::Reversion.revertir!(contabilizar!(@empresa, [ [ "110101", 1, 0 ], [ "420103", 0, 1 ] ]), motivo: " ") }
    end
  end

  test "Balanza, Mayor y Diario: saldos con la naturaleza de la cuenta, grupos que suman y totales que cuadran" do
    mes = @hoy.beginning_of_month
    contabilizar!(@empresa, [ [ "110101", 100_000, 0 ], [ "310101", 0, 100_000 ] ], fecha: mes.prev_month, concepto: "Capital")
    contabilizar!(@empresa, [ [ "610104", 12_000, 0 ], [ "110101", 0, 12_000 ] ], fecha: mes, concepto: "Pago de la luz")
    contabilizar!(@empresa, [ [ "110101", 30_000, 0 ], [ "420103", 0, 30_000 ] ], fecha: @hoy, concepto: "Otro ingreso",
                                                                                   tienda: tiendas(:centro))

    en_tenant do
      balanza = Contabilidad::Balanza.new(desde: mes, hasta: @hoy)
      fila = ->(codigo) { balanza.filas.find { |f| f.cuenta.codigo == codigo } }
      assert_equal [ 100_000, 30_000, 12_000, 118_000 ], fila.("110101").to_h.values_at(:saldo_inicial, :debe, :haber, :saldo_final)
      assert_equal 118_000, fila.("1").saldo_final, "el grupo Activo suma a sus hijas"
      assert_equal [ 100_000, 0, 0, 100_000 ], fila.("310101").to_h.values_at(:saldo_inicial, :debe, :haber, :saldo_final)
      assert_equal 30_000, fila.("420103").saldo_final, "un ingreso tiene saldo positivo (acreedor)"
      assert balanza.cuadra?
      assert_equal 42_000, balanza.total_debe

      mayor = Contabilidad::Mayor.new(cuenta: CuentaContable.codigo!("110101"), desde: mes, hasta: @hoy)
      assert_equal 100_000, mayor.saldo_inicial
      assert_equal [ 88_000, 118_000 ], mayor.movimientos.map(&:saldo)
      assert_equal 118_000, mayor.saldo_final
      assert_equal 118_000, Contabilidad::Mayor.new(cuenta: CuentaContable.codigo!("11"), desde: mes, hasta: @hoy).saldo_final

      de_la_tienda = Contabilidad::Balanza.new(desde: mes, hasta: @hoy, tienda: tiendas(:centro))
      assert_equal [ 30_000, 0 ], de_la_tienda.filas.find { |f| f.cuenta.codigo == "110101" }.to_h.values_at(:debe, :haber)

      diario = Contabilidad::LibroDiario.new(desde: mes, hasta: @hoy)
      assert_equal [ "Pago de la luz", "Otro ingreso" ], diario.partidas.map(&:concepto)
      assert_equal diario.total_debe, diario.total_haber
    end
  end

  test "aislamiento entre empresas" do
    otra = empresas(:secundaria)
    activar_contabilidad!(otra)
    contabilizar!(@empresa, [ [ "110101", 100, 0 ], [ "310101", 0, 100 ] ])
    contabilizar!(otra, [ [ "110101", 100, 0 ], [ "310101", 0, 100 ] ])
    con_tenant(otra) { ErrorContabilizacion.anotar!(origen_type: "Factura", origen_id: 1, evento: "emision", mensaje: "x") }
    con_tenant(@empresa) { ErrorContabilizacion.anotar!(origen_type: "Factura", origen_id: 1, evento: "emision", mensaje: "x") }

    [ CuentaContable, PeriodoContable, Partida, PartidaLinea, CuentaEnlace, CategoriaGasto, ErrorContabilizacion ].each do |modelo|
      assert_aislado(modelo, propia: @empresa, ajena: otra)
      assert_aislado(modelo, propia: otra, ajena: @empresa)
    end
    con_tenant(@empresa) do
      assert_equal 100, Contabilidad::Balanza.new(desde: @empresa.contabilidad_desde, hasta: @hoy).total_debe
    end
  end
end
