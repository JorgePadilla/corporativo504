require "test_helper"

# "Que todo cuadre" (Contabilidad::Conciliacion), la apertura (Contabilidad::Apertura) y el cierre de mes
# (Contabilidad::CierreMes), con un mes simulado de punta a punta con los servicios reales del POS.
class Contabilidad::CuadreYCierreTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper
  include ActiveSupport::Testing::TimeHelpers

  RTN = "08019005123499"

  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # Caja 1, Tienda Centro, fondo L 500
    @mes = Reportes::Periodo.hoy.beginning_of_month.prev_month
    @zona = ActiveSupport::TimeZone[Reportes::Periodo::ZONA]
  end

  def en_tenant(&) = con_tenant(@empresa, &)
  def el_dia(dia, hora = 9, &) = travel_to(@zona.local(@mes.year, @mes.month, dia, hora), &)
  def linea(producto, cantidad = 1_000) = { producto: productos(producto), cantidad_milesimas: cantidad, descuento_centavos: 0 }

  def cobrar!(lineas:, forma: :efectivo, **opciones)
    Ventas::Cobrar.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).cobrar!(lineas: lineas, forma: forma, **opciones).factura
  end

  def periodo(fecha) = en_tenant { PeriodoContable.para!(fecha) }
  def cuadre(fecha, tienda: nil) = Contabilidad::Conciliacion.new(periodo(fecha), tienda: tienda)
  def estados(cuadre) = cuadre.verificaciones.to_h { |v| [ v.clave, v.estado ] }

  # Un mes del POS: carga previa al inicio, ventas en efectivo, tarjeta y con RTN, nota de crédito, recibo facturado,
  # movimientos de caja, venta sin existencia y compra que reinicia el costo promedio, y el cierre del turno con faltante.
  def mes_de_ventas!
    travel_to(@zona.local(@mes.prev_month.year, @mes.prev_month.month, 28, 9)) do
      entrada!(productos(:arroz), 20_000)
      entrada!(productos(:frijol), 10_000)
    end
    el_dia(2, 8) do
      @sesion.update_columns(abierta_at: Time.current)
      activar_contabilidad!(@empresa, desde: @mes)
    end
    el_dia(2) do
      @efectivo = cobrar!(lineas: [ linea(:arroz, 2_000) ], efectivo_recibido_centavos: 5_000)
      @tarjeta = cobrar!(lineas: [ linea(:frijol, 2_000) ], forma: :tarjeta, referencia: "V-1")
      @con_rtn = cobrar!(lineas: [ linea(:arroz, 3_000) ], cliente_documento: RTN, cliente_nombre: "Constructora del Norte")
      nc = Facturacion::NotaCredito.new(factura: @con_rtn, sesion_caja: @sesion, usuario: usuarios(:supervisor))
      @nota = nc.emitir!(cantidades: { nc.lineas.first.clave => 1_000 }, motivo: "Devolución", forma_pago: "efectivo")
      recibo = Ventas::EmitirRecibo.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).emitir!(lineas: [ linea(:frijol) ], forma: :efectivo).recibo
      Ventas::FacturarRecibo.new(recibo: recibo, sesion_caja: @sesion, usuario: usuarios(:cajero)).facturar!
      @pendiente = Ventas::EmitirRecibo.new(sesion_caja: @sesion, usuario: usuarios(:cajero)).emitir!(lineas: [ linea(:arroz) ], forma: :efectivo).recibo
      en_tenant { MovimientoCaja.registrar!(sesion_caja: @sesion, tipo: :salida, monto_centavos: 1_000, motivo: "Hielo", usuario: usuarios(:cajero)) }
      cobrar!(lineas: [ linea(:cerveza) ])                 # sin existencia: sale a L 22.00
      entrada!(productos(:cerveza), 5_000, costo: 2_500)   # el promedio se reinicia a L 25.00
    end
    el_dia(2, 18) do
      esperado = en_tenant { @sesion.reload.efectivo_esperado_actual_centavos }
      en_tenant { @sesion.cerrar!(efectivo_contado_centavos: esperado - 100) }
    end
  end

  def apertura!
    partida = en_tenant { Contabilidad::Apertura.new(@empresa).borrador!(usuario: usuarios(:admin)) }
    en_tenant { partida.reload.contabilizar! }
  end

  test "un mes simulado: todo cuadra, la valuación avisa, el cierre la ajusta, numera las partidas sin huecos y guarda el cuadre" do
    mes_de_ventas!
    el_dia(3) do
      barrer!(@empresa)
      assert_equal :aviso, estados(cuadre(@mes))[:valuacion], "sin la apertura, Inventario no tiene saldo inicial"
      assert_match "apertura", Contabilidad::CierreMes.new(periodo(@mes), usuario: usuarios(:admin)).impedimentos(barrer: false).join

      partida = apertura!
      en_tenant do
        assert partida.tipo_apertura? && partida.estado_contabilizada?
        assert_equal @mes, partida.fecha
        inventario = partida.lineas.find { |l| l.cuenta_contable.codigo == "110301" }
        assert_equal 20 * 1_700 + 10 * 2_000, inventario.debe_centavos, "el inventario al inicio, calculado del kardex"
        assert_equal "Diferencia de apertura", partida.lineas.find { |l| l.cuenta_contable.codigo == "310501" }.descripcion
      end

      estados = estados(cuadre(@mes))
      assert_equal %i[ok], estados.except(:valuacion).values.uniq, cuadre(@mes).verificaciones.reject(&:ok?).map { |v| [ v.titulo, v.detalle ] }.inspect
      assert_equal :aviso, estados[:valuacion], "la cerveza vendida sin existencia salió a L 22.00 y el promedio quedó en L 25.00"
      assert_equal :ok, estados(cuadre(@mes, tienda: tiendas(:centro)))[:caja]
      assert_includes cuadre(@mes).verificaciones.find { |v| v.clave == :recibos }.detalle.first, "1 recibos pendientes"
    end

    el_dia(10) { assert_includes Contabilidad::CierreMes.new(periodo(@mes), usuario: usuarios(:admin)).impedimentos, "#{periodo(@mes).nombre} todavía no termina." }

    travel_to(@zona.local(@mes.next_month.year, @mes.next_month.month, 2, 10)) do
      Facturacion::Anulacion.new(factura: @tarjeta, usuario: usuarios(:supervisor)).anular!(motivo: "Tarjeta rechazada")
      cerrado = Contabilidad::CierreMes.new(periodo(@mes), usuario: usuarios(:admin)).cerrar!
      en_tenant do
        assert cerrado.estado_cerrado?
        numeros = Partida.contabilizadas.entre(@mes, @mes.end_of_month).order(:numero).pluck(:numero, :fecha)
        assert_equal (1..numeros.size).to_a, numeros.map(&:first), "correlativo sin huecos"
        assert_equal numeros.map(&:last).sort, numeros.map(&:last), "en orden de fecha"
        ajuste = Partida.tipo_ajuste.sole
        assert_equal @mes.end_of_month, ajuste.fecha
        assert_equal [ [ "110301", 0, 300 ], [ "510102", 300, 0 ] ], asientos(ajuste)
        assert_equal "ok", cerrado.conciliacion["verificaciones"].find { |v| v["clave"] == "inventario" }["estado"]
        assert_nil Partida.where(fecha: @mes.next_month..).where.not(numero: nil).first, "el mes siguiente sigue sin numerar"
      end
      assert_equal :ok, estados(cuadre(@mes))[:valuacion], "después del ajuste, el inventario vale lo del costo promedio"

      barrer!(@empresa)
      siguiente = cuadre(@mes.next_month)
      assert siguiente.cuadra?, siguiente.verificaciones.reject(&:ok?).map(&:detalle).inspect
      assert_includes siguiente.verificaciones.find { |v| v.clave == :ventas }.detalle.last, @tarjeta.numero, "la anulación de otro mes se informa"

      tarde = contabilizar!(@empresa, [ [ "610105", 5_000, 0 ], [ "110101", 0, 5_000 ] ], fecha: @mes + 14, concepto: "Agua de noviembre")
      en_tenant do
        assert_equal @mes.next_month, tarde.fecha, "un mes cerrado no recibe partidas: va al siguiente, extemporánea"
        assert_equal @mes + 14, tarde.fecha_origen
      end
    end
  end

  test "el cierre se niega con pendientes, errores, borradores, sin apertura o si el mes anterior está abierto" do
    mes_de_ventas!
    travel_to(@zona.local(@mes.next_month.next_month.year, @mes.next_month.next_month.month, 3, 9)) do
      en_tenant { CuentaEnlace.find_by!(clave: "costo_ventas", tienda_id: nil).delete }
      borrador = en_tenant { Partida.create!(fecha: @mes + 5, concepto: "Pendiente", tipo: "manual", usuario: usuarios(:admin)) }
      cierre = Contabilidad::CierreMes.new(periodo(@mes), usuario: usuarios(:admin))
      motivos = cierre.impedimentos.join(" ")
      assert_match "Falta contabilizar la partida de apertura", motivos
      assert_match "borrador", motivos
      assert_match "No cuadra: Todo lo del POS tiene su partida", motivos
      assert en_tenant { ErrorContabilizacion.abiertos.exists? }, "la venta con costo no se pudo contabilizar"

      error = assert_raises(Contabilidad::Error) { cierre.cerrar! }
      assert_match "No se puede cerrar", error.message
      assert en_tenant { periodo(@mes).reload.estado_abierto? }
      assert_match "Primero cierre", Contabilidad::CierreMes.new(periodo(@mes.next_month), usuario: usuarios(:admin)).impedimentos.join(" ")
      en_tenant { borrador.destroy! }
    end
  end

  test "reabrir: con motivo y solo el último mes cerrado; lo nuevo se numera al cerrar de nuevo, después de lo ya numerado" do
    mes_de_ventas!
    travel_to(@zona.local(@mes.next_month.year, @mes.next_month.month, 2, 10)) do
      barrer!(@empresa)
      apertura!
      Contabilidad::CierreMes.new(periodo(@mes), usuario: usuarios(:admin)).cerrar!
      ultimo = en_tenant { Partida.where(ejercicio: @mes.year).maximum(:numero) }

      cierre = Contabilidad::CierreMes.new(periodo(@mes), usuario: usuarios(:admin))
      assert_raises(Contabilidad::Error) { cierre.reabrir!(motivo: " ") }
      cierre.reabrir!(motivo: "Faltó la planilla")
      en_tenant do
        assert periodo(@mes).estado_abierto?
        assert_equal "Faltó la planilla", periodo(@mes).motivo_reapertura
        assert_equal usuarios(:admin).id, periodo(@mes).reabierto_por_id
      end

      planilla = contabilizar!(@empresa, [ [ "610101", 900_000, 0 ], [ "110101", 0, 900_000 ] ], fecha: @mes + 27, concepto: "Planilla")
      Contabilidad::CierreMes.new(periodo(@mes), usuario: usuarios(:admin)).cerrar!
      en_tenant { assert_equal ultimo + 1, planilla.reload.numero, "lo ya numerado no cambia; lo nuevo sigue" }
    end
  end

  test "el cuadre detecta una venta cuyo kardex no se contabilizó y una partida manual en ventas no la tapa" do
    mes_de_ventas!
    el_dia(3) do
      barrer!(@empresa)
      apertura!
      en_tenant do
        partida = Partida.find_by!(origen: @efectivo, evento: "emision")
        assert_raises(ActiveRecord::StatementInvalid) { PartidaKardex.where(partida_id: partida.id).delete_all }
      end
      contabilizar!(@empresa, [ [ "110101", 1_000, 0 ], [ "410101", 0, 1_000 ] ], fecha: @mes + 2, concepto: "Venta escrita a mano")
      assert_equal :ok, estados(cuadre(@mes))[:ventas], "las ventas se comparan con las partidas de las facturas"

      bodega = bodegas(:centro)
      en_tenant { MovimientoInventario.insert_all!([ { empresa_id: @empresa.id, bodega_id: bodega.id, producto_id: productos(:arroz).id, tipo: "ajuste",
                                                       cantidad_milesimas: -1_000, costo_unit_centavos: 1_700, referencia: "SIN-PARTIDA",
                                                       created_at: Time.current, updated_at: Time.current } ]) }
      estados = estados(cuadre(@mes))
      assert_equal :error, estados[:inventario], "un movimiento sin partida descuadra el inventario"
      assert_equal :error, estados[:completitud]
    end
  end

  test "el panel de cuadre y el cierre ven solo la empresa: otra empresa no cambia el cuadre" do
    mes_de_ventas!
    el_dia(3) do
      barrer!(@empresa)
      apertura!
      antes = cuadre(@mes).verificaciones.map(&:para_guardar)
      otra = empresas(:secundaria)
      activar_contabilidad!(otra, desde: @mes)
      entrada!(productos(:clavos), 1_000, bodega: bodegas(:segunda))
      Ventas::Cobrar.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                    .cobrar!(lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000, descuento_centavos: 0 } ], forma: :efectivo)
      barrer!(otra)
      assert_equal antes, cuadre(@mes).verificaciones.map(&:para_guardar)
    end
  end
end
