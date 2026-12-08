require "test_helper"

# Caja chica (frente caja-chica): saldo, reglas de los movimientos y la reposición desde la caja de ventas, que
# registra en una transacción la salida del turno y la reposición, y baja el efectivo esperado del arqueo.
class CajaChicaOperacionTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @caja = caja_chica!(tiendas(:centro), fondo: 100_000)
    @admin = usuarios(:admin)
    @sesion = sesiones_caja(:abierta) # caja1 (centro), fondo L 500.00, sin ventas
  end

  def esperado(sesion) = con_tenant(@empresa) { CierreSesion.find(sesion.id).efectivo_esperado_calculado_centavos }

  test "saldo: fondo − gastos + reposiciones ± ajustes, igual en CajaChica y en CajaChica::Saldos" do
    movimiento_chica!(@caja, :gasto, 30_000)
    movimiento_chica!(@caja, :gasto, 5_050)
    movimiento_chica!(@caja, :reposicion, 20_000)
    movimiento_chica!(@caja, :ajuste, -1_000)
    movimiento_chica!(@caja, :ajuste, 250)

    con_tenant(@empresa) do
      assert_equal 84_200, @caja.saldo_centavos # 100,000 − 35,050 + 20,000 − 1,000 + 250
      norte = CajaChica.create!(tienda: tiendas(:norte), fondo_centavos: 50_000)
      assert_equal({ @caja.id => 84_200, norte.id => 50_000 }, CajaChica::Saldos.de([ @caja, norte ]))
      refute CajaChica::Saldos.baja?(@caja, 84_200)
      assert CajaChica::Saldos.baja?(@caja, 19_999)
      refute CajaChica::Saldos.baja?(@caja, 20_000)
    end
  end

  test "un gasto con categoría, descripción y comprobante baja el saldo" do
    con_tenant(@empresa) do
      operacion = operacion_chica(@caja, @admin, tipo: "gasto", monto: "250.00", categoria: "combustible",
                                                 descripcion: "  Gasolina de la moto  ", comprobante: archivo_comprobante("factura.png", "image/png"))
      assert operacion.guardar, operacion.errors.full_messages.to_sentence
      movimiento = operacion.movimiento
      assert_equal [ "gasto", "combustible", 25_000, "Gasolina de la moto" ],
                   movimiento.reload.values_at(:tipo, :categoria, :monto_centavos, :descripcion)
      assert movimiento.comprobante.attached?
      assert_equal "image/png", movimiento.comprobante.blob.content_type
      assert_equal "factura.png", movimiento.comprobante.filename.to_s
      assert_equal 75_000, @caja.saldo_centavos
    end
  end

  test "un gasto mayor que el saldo se rechaza con un mensaje claro y no se guarda" do
    movimiento_chica!(@caja, :gasto, 90_000)
    con_tenant(@empresa) do
      operacion = operacion_chica(@caja, @admin, tipo: "gasto", monto: "100.01", categoria: "limpieza", descripcion: "Escobas")
      refute operacion.guardar
      assert_equal [ "El gasto de L 100.01 es mayor que el saldo de la caja chica (L 100.00). Registre primero una reposición." ],
                   operacion.errors.full_messages
      assert_equal 1, MovimientoCajaChica.count

      exacto = operacion_chica(@caja, @admin, tipo: "gasto", monto: "100", categoria: "limpieza", descripcion: "Escobas")
      assert exacto.guardar, exacto.errors.full_messages.to_sentence
      assert_equal 0, @caja.saldo_centavos
    end
  end

  test "validaciones del formulario: tipo, categoría, monto, descripción, signo y comprobante" do
    con_tenant(@empresa) do
      sin_nada = operacion_chica(@caja, @admin, tipo: "gasto", monto: "", categoria: "", descripcion: "")
      refute sin_nada.guardar
      assert_includes sin_nada.errors.full_messages, "Categoría no es válida"
      assert_includes sin_nada.errors.full_messages, "Monto no puede estar en blanco"
      assert_includes sin_nada.errors.full_messages, "Descripción no puede estar en blanco"

      refute operacion_chica(@caja, @admin, tipo: "robo", monto: "5", descripcion: "x").guardar
      mal_escrito = operacion_chica(@caja, @admin, tipo: "gasto", monto: "1,5", categoria: "otro", descripcion: "x")
      refute mal_escrito.guardar
      assert_match(/no es válido: escriba solo números/, mal_escrito.errors.full_messages.to_sentence)
      cero = operacion_chica(@caja, @admin, tipo: "gasto", monto: "0.00", categoria: "otro", descripcion: "x")
      refute cero.guardar
      assert_includes cero.errors.full_messages, "Monto debe ser mayor que cero"

      ajuste = operacion_chica(@caja, @admin, tipo: "ajuste", monto: "5", descripcion: "")
      refute ajuste.guardar
      assert_includes ajuste.errors.full_messages, "Ajuste escoja si suma o resta"
      assert_includes ajuste.errors.full_messages, "Descripción no puede estar en blanco"

      falso = operacion_chica(@caja, @admin, tipo: "gasto", monto: "5", categoria: "otro", descripcion: "x",
                                             comprobante: archivo_comprobante("falsa.jpg", "image/jpeg"))
      refute falso.guardar
      assert_match(/Comprobante debe ser una imagen JPG, PNG o WEBP, o un PDF/, falso.errors.full_messages.to_sentence)
      assert_equal 0, MovimientoCajaChica.count
    end
  end

  test "ajuste con signo: resta o suma y no deja el saldo negativo" do
    con_tenant(@empresa) do
      resta = operacion_chica(@caja, @admin, tipo: "ajuste", signo: "resta", monto: "20", descripcion: "Conteo del viernes")
      assert resta.guardar, resta.errors.full_messages.to_sentence
      assert_equal(-2_000, resta.movimiento.monto_centavos)
      suma = operacion_chica(@caja, @admin, tipo: "ajuste", signo: "suma", monto: "5.50", descripcion: "Sobrante")
      assert suma.guardar
      assert_equal 98_550, @caja.saldo_centavos

      negativo = operacion_chica(@caja, @admin, tipo: "ajuste", signo: "resta", monto: "985.51", descripcion: "x")
      refute negativo.guardar
      assert_match(/dejaría la caja chica con saldo negativo/, negativo.errors.full_messages.to_sentence)
    end
  end

  test "una caja chica desactivada no registra movimientos" do
    con_tenant(@empresa) do
      @caja.update!(activa: false)
      operacion = operacion_chica(@caja, @admin, tipo: "reposicion", monto: "10", origen: "externo")
      refute operacion.guardar
      assert_equal [ "La caja chica de Tienda Centro está desactivada." ], operacion.errors.full_messages
    end
  end

  test "reposición desde la caja de ventas: salida del turno y reposición juntas; el esperado del arqueo baja" do
    movimiento_chica!(@caja, :gasto, 30_000)
    assert_equal 50_000, esperado(@sesion)

    con_tenant(@empresa) do
      operacion = operacion_chica(@caja, @admin, tipo: "reposicion", origen: "caja", monto: "300", sesion_caja: @sesion)
      assert operacion.guardar, operacion.errors.full_messages.to_sentence

      reposicion = operacion.movimiento.reload
      salida = reposicion.movimiento_caja
      assert_equal [ "reposicion", 30_000 ], reposicion.values_at(:tipo, :monto_centavos)
      assert_equal "Reposición desde Caja 1 (turno de #{usuarios(:cajero).nombre})", reposicion.descripcion
      assert_equal [ @sesion.id, "salida", 30_000, "Reposición caja chica", @admin.id ],
                   salida.values_at(:sesion_caja_id, :tipo, :monto_centavos, :motivo, :usuario_id)
      assert_equal 100_000, @caja.saldo_centavos
    end
    assert_equal 20_000, esperado(@sesion) # 50,000 de fondo − 30,000 que salieron a la caja chica

    # Al cerrar, el esperado guardado ya trae la salida: contar L 200.00 cuadra.
    con_tenant(@empresa) do
      SesionCaja.find(@sesion.id).cerrar!(efectivo_contado_centavos: 20_000)
      assert_equal 0, SesionCaja.find(@sesion.id).diferencia_centavos
    end
  end

  test "si la reposición falla después de la salida del turno, no queda ninguna de las dos" do
    con_tenant(@empresa) do
      operacion = operacion_chica(@caja, @admin, tipo: "reposicion", origen: "caja", monto: "100", sesion_caja: @sesion)
      operacion.define_singleton_method(:descripcion_final) { "x" * 300 } # el modelo la rechaza (máximo 200)
      refute operacion.guardar
      assert_match(/Descripción/, operacion.errors.full_messages.to_sentence)
      assert_empty MovimientoCaja.where(sesion_caja: @sesion).to_a
      assert_equal 0, MovimientoCajaChica.count
    end
    assert_equal 50_000, esperado(@sesion)
  end

  test "la reposición desde la caja no pasa del efectivo de la gaveta ni sale de un turno cerrado o de otra tienda" do
    con_tenant(@empresa) do
      mucha = operacion_chica(@caja, @admin, tipo: "reposicion", origen: "caja", monto: "500.01", sesion_caja: @sesion)
      refute mucha.guardar
      assert_equal [ "La salida es mayor que el efectivo que debería haber en la caja." ], mucha.errors.full_messages

      norte = SesionCaja.abrir!(caja: cajas(:caja_norte), usuario: @admin, fondo_inicial_centavos: 100_000)
      otra_tienda = operacion_chica(@caja, @admin, tipo: "reposicion", origen: "caja", monto: "10", sesion_caja: norte)
      refute otra_tienda.guardar
      assert_equal [ "El turno de Caja Norte es de otra tienda." ], otra_tienda.errors.full_messages

      sin_turno = operacion_chica(@caja, @admin, tipo: "reposicion", origen: "caja", monto: "10")
      refute sin_turno.guardar
      assert_equal [ "Escoja el turno de caja del que sale el efectivo." ], sin_turno.errors.full_messages

      # Cargado antes de que otra pestaña lo cerrara: MovimientoCaja::Registro lo relee en la transacción.
      cargada = SesionCaja.find(@sesion.id)
      SesionCaja.find(@sesion.id).cerrar!(efectivo_contado_centavos: 50_000)
      cerrada = operacion_chica(@caja, @admin, tipo: "reposicion", origen: "caja", monto: "10", sesion_caja: cargada)
      refute cerrada.guardar
      assert_equal [ "El turno de caja ya está cerrado." ], cerrada.errors.full_messages

      assert_equal 0, MovimientoCajaChica.count
      assert_empty MovimientoCaja.all.to_a
    end
  end

  test "reporte del periodo: saldo inicial y final, gastos por categoría, reposiciones y ajustes" do
    hoy = Reportes::Periodo.dia
    ayer = hoy.begin - 2.hours
    movimiento_chica!(@caja, :gasto, 10_000, categoria: "limpieza", creado_at: ayer)
    movimiento_chica!(@caja, :gasto, 4_000, categoria: "combustible", creado_at: hoy.begin + 1.hour)
    movimiento_chica!(@caja, :gasto, 6_000, categoria: "combustible", creado_at: hoy.begin + 2.hours)
    movimiento_chica!(@caja, :gasto, 1_500, categoria: "papeleria", creado_at: hoy.begin + 3.hours)
    movimiento_chica!(@caja, :reposicion, 8_000, creado_at: hoy.begin + 4.hours)
    movimiento_chica!(@caja, :ajuste, -500, creado_at: hoy.begin + 5.hours)

    con_tenant(@empresa) do
      reporte = CajaChica::Reporte.new(caja_chica: @caja, periodo: "dia", fecha: Reportes::Periodo.hoy)
      assert_equal 90_000, reporte.saldo_inicial
      assert_equal [ 11_500, 8_000, -500 ], [ reporte.total_gastos, reporte.total_reposiciones, reporte.total_ajustes ]
      assert_equal 86_000, reporte.saldo_final
      assert_equal @caja.saldo_centavos, reporte.saldo_final
      assert_equal [ [ "combustible", 10_000, 2 ], [ "papeleria", 1_500, 1 ] ], reporte.gastos_por_categoria
      assert_equal 5, reporte.movimientos.size
      assert_equal 3, CajaChica::Reporte.new(caja_chica: @caja, periodo: "dia", fecha: Reportes::Periodo.hoy, tipo: "gasto").movimientos.size

      mes = CajaChica::Reporte.new(caja_chica: @caja, periodo: "inventado", fecha: Reportes::Periodo.hoy)
      assert_equal "mes", mes.periodo
    end
  end

  test "aislamiento entre empresas de cajas chicas y sus movimientos" do
    ajena = caja_chica!(tiendas(:segunda), fondo: 50_000)
    movimiento_chica!(ajena, :gasto, 1_000, usuario: usuarios(:cajero_segunda))
    movimiento_chica!(@caja, :gasto, 1_000)

    assert_aislado(CajaChica, propia: @empresa, ajena: empresas(:secundaria))
    assert_aislado(MovimientoCajaChica, propia: @empresa, ajena: empresas(:secundaria))
    con_tenant(@empresa) { assert_equal({ @caja.id => 99_000 }, CajaChica::Saldos.de(CajaChica.all.to_a)) }
  end
end
