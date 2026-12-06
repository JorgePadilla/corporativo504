require "test_helper"

class CajaCuadreTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @abierta = sesiones_caja(:abierta)
  end

  test "abrir! crea el turno y no permite dos abiertos en la misma caja" do
    con_tenant(@empresa) do
      sesion = SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:cajero), fondo_inicial_centavos: 75_000)
      assert sesion.abierta?
      assert_equal 75_000, sesion.efectivo_esperado_actual_centavos

      error = assert_raises(SesionCaja::Cuadre::Error) do
        SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:supervisor), fondo_inicial_centavos: 0)
      end
      assert_match "ya tiene un turno abierto", error.message
    end
  end

  test "el índice parcial una_sesion_abierta se traduce a un error de negocio" do
    con_tenant(@empresa) do
      caja = cajas(:caja1)
      caja.define_singleton_method(:sesion_abierta) { nil } # simula la carrera: la revisión previa no lo ve
      error = assert_raises(SesionCaja::Cuadre::Error) do
        SesionCaja.abrir!(caja: caja, usuario: usuarios(:supervisor), fondo_inicial_centavos: 0)
      end
      assert_match "ya tiene un turno abierto", error.message
    end
  end

  test "no abre una caja desactivada ni con fondo negativo" do
    con_tenant(@empresa) do
      cajas(:caja2).update!(activa: false)
      assert_raises(SesionCaja::Cuadre::Error) do
        SesionCaja.abrir!(caja: cajas(:caja2).reload, usuario: usuarios(:cajero), fondo_inicial_centavos: 0)
      end
      cajas(:caja2).update!(activa: true)
      assert_raises(SesionCaja::Cuadre::Error) do
        SesionCaja.abrir!(caja: cajas(:caja2).reload, usuario: usuarios(:cajero), fondo_inicial_centavos: -1)
      end
    end
  end

  test "cerrar! guarda esperado, contado y diferencia y no se cierra dos veces" do
    venta!(@abierta, :efectivo, [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ]) # L 21.50
    con_tenant(@empresa) do
      MovimientoCaja.registrar!(sesion_caja: @abierta, tipo: :salida, monto_centavos: 1_500, motivo: "Hielo",
                                usuario: usuarios(:cajero))
      assert_equal 50_000 + 2_150 - 1_500, @abierta.efectivo_esperado_actual_centavos

      @abierta.cerrar!(efectivo_contado_centavos: 50_000, notas: "  Faltó cambio  ")
      assert @abierta.cerrada?
      assert_equal 50_650, @abierta.efectivo_esperado_centavos
      assert_equal(-650, @abierta.diferencia_centavos)
      assert_equal "Faltó cambio", @abierta.notas
      assert_equal "Faltante", @abierta.resultado_cierre
      assert_equal 50_650, @abierta.efectivo_esperado_vigente_centavos

      assert_raises(SesionCaja::Cuadre::Error) { @abierta.cerrar!(efectivo_contado_centavos: 50_650) }
      assert_equal(-650, @abierta.reload.diferencia_centavos)
    end
  end

  test "cerrar! rechaza contados que no son centavos enteros no negativos" do
    con_tenant(@empresa) do
      assert_raises(SesionCaja::Cuadre::Error) { @abierta.cerrar!(efectivo_contado_centavos: -1) }
      assert_raises(SesionCaja::Cuadre::Error) { @abierta.cerrar!(efectivo_contado_centavos: 10.5) }
      assert @abierta.reload.abierta?
    end
  end

  test "aprobar_diferencia! solo con diferencia pendiente" do
    con_tenant(@empresa) do
      @abierta.cerrar!(efectivo_contado_centavos: 50_000)
      assert @abierta.cuadrada?
      assert_raises(SesionCaja::Cuadre::Error) { @abierta.aprobar_diferencia!(supervisor: usuarios(:supervisor)) }

      otra = SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:cajero), fondo_inicial_centavos: 10_000)
      otra.cerrar!(efectivo_contado_centavos: 12_000)
      assert otra.sobrante?
      assert_includes SesionCaja.por_aprobar, otra
      otra.aprobar_diferencia!(supervisor: usuarios(:supervisor))
      assert otra.aprobada?
      assert_equal usuarios(:supervisor), otra.supervisor
      refute_includes SesionCaja.por_aprobar, otra
      assert_raises(SesionCaja::Cuadre::Error) { otra.aprobar_diferencia!(supervisor: usuarios(:admin)) }
    end
  end

  test "no se registran movimientos en un turno cerrado" do
    con_tenant(@empresa) do
      @abierta.cerrar!(efectivo_contado_centavos: 50_000)
      movimiento = MovimientoCaja.new(sesion_caja: @abierta, tipo: "salida", monto_centavos: 100, motivo: "x",
                                      usuario: usuarios(:cajero))
      refute movimiento.valid?
      assert_includes movimiento.errors[:base], "El turno de caja ya está cerrado."
    end
  end

  test "Cajas::Rutas reconoce las rutas congeladas que ya existen" do
    assert Cajas::Rutas.existe?(:caja_abrir)
    assert Cajas::Rutas.existe?("caja_cierre")
    refute Cajas::Rutas.existe?(:ruta_que_no_existe)
  end

  test "Cajas::Monto convierte texto a centavos sin float" do
    assert_equal 150_000, Cajas::Monto.parse("1,500.00")
    assert_equal 150_000, Cajas::Monto.parse("1500")
    assert_equal 8_550, Cajas::Monto.parse("L 85.5")
    assert_equal 50, Cajas::Monto.parse(".50")
    assert_equal 0, Cajas::Monto.parse("0")
    assert_equal 123_456_789, Cajas::Monto.parse("1,234,567.89")
    assert_nil Cajas::Monto.parse("  ")
    [ "1,5", "12,34", "1.234", "-5", "abc", "1 000", "01,000" ].each do |malo|
      assert_raises(ArgumentError, malo) { Cajas::Monto.parse(malo) }
    end
    assert_raises(TypeError) { Cajas::Monto.parse(1.5) }
  end

  test "Cajas::Conteo suma por denominación en centavos y rechaza cantidades inválidas" do
    conteo = Cajas::Conteo.new({ "50000" => "2", "2000" => "4", "100" => " 4 ", "50" => "1", "1" => "" })
    assert conteo.valid?
    assert_equal 108_450, conteo.total_centavos
    assert_equal 4, Cajas::Conteo::DENOMINACIONES.count { |d| conteo.cantidad(d).positive? }

    malo = Cajas::Conteo.new({ "50000" => "-1", "20" => "1.5" })
    refute malo.valid?
    assert_equal 2, malo.errores.size
    assert_equal 0, malo.total_centavos
  end
end
