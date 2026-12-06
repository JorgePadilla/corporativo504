require "test_helper"

class VistasTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
    @numero = 0
  end

  def factura!(tipo: "01", total:, pagos:, estado: "emitida", creada: Time.current, **extra)
    @numero += 1
    rango = tipo == "06" ? cai_rangos(:caja1_nota_credito) : cai_rangos(:caja1_factura)
    factura = Factura.create!(
      tienda: tiendas(:centro), sesion_caja: @sesion, cai_rango: rango, tipo_documento: tipo,
      numero: format("000-001-%s-%08d", tipo, @numero), total_centavos: total, subtotal_g15_centavos: total,
      usuario: usuarios(:cajero), documento: { "correlative" => "x" }, estado: estado, created_at: creada,
      **(estado == "anulada" ? { anulada_at: Time.current, motivo_anulacion: "Error" } : {}), **extra
    )
    pagos.each { |forma, monto, extra_pago| factura.pagos.create!(forma: forma, monto_centavos: monto, **(extra_pago || {})) }
    factura
  end

  test "v_cierre_sesion suma por forma de pago sin multiplicar y resta devoluciones en efectivo" do
    con_tenant(@empresa) do
      factura!(total: 10_000, pagos: [ [ "efectivo", 6_000, { efectivo_recibido_centavos: 10_000, vuelto_centavos: 4_000 } ],
                                       [ "tarjeta", 4_000 ] ])
      factura!(total: 5_000, pagos: [ [ "efectivo", 2_000 ], [ "efectivo", 3_000 ] ])
      factura!(total: 7_000, pagos: [ [ "transferencia", 7_000 ] ], estado: "anulada")
      factura!(tipo: "06", total: 1_500, pagos: [ [ "efectivo", 1_500 ] ])
      factura!(tipo: "06", total: 800, pagos: [ [ "tarjeta", 800 ] ])
      @sesion.movimientos_caja.create!(tipo: "entrada", monto_centavos: 1_000, motivo: "Cambio", usuario: usuarios(:cajero))
      @sesion.movimientos_caja.create!(tipo: "salida", monto_centavos: 2_500, motivo: "Hielo", usuario: usuarios(:cajero))

      cierre = CierreSesion.find(@sesion.id)

      assert_equal 11_000, cierre.efectivo, "solo efectivo de facturas 01 emitidas"
      assert_equal 4_000, cierre.tarjeta, "la tarjeta de la nota de crédito no cuenta"
      assert_equal 0, cierre.transferencia, "la factura anulada no cuenta"
      assert_equal 1_500, cierre.devoluciones_efectivo
      assert_equal(-1_500, cierre.neto_movimientos)
      assert_equal 1, cierre.anuladas
      assert_equal "000-001-01-00000001", cierre.primera_factura
      assert_equal "000-001-01-00000003", cierre.ultima_factura
      # fondo 500.00 + efectivo 110.00 − devoluciones 15.00 + entradas 10.00 − salidas 25.00
      assert_equal 50_000 + 11_000 - 1_500 + 1_000 - 2_500, cierre.efectivo_esperado_calculado_centavos
      assert_nil cierre.efectivo_esperado_guardado_centavos, "el turno sigue abierto"
      assert_equal tiendas(:centro).id, cierre.tienda_id
    end
  end

  # QA: el lector Ruby (calculado) tapaba la columna guardada del mismo nombre; pick/sum en SQL no coincidían.
  test "el efectivo esperado calculado es el mismo en Ruby y en SQL (pick y sum)" do
    con_tenant(@empresa) do
      factura!(total: 10_000, pagos: [ [ "efectivo", 10_000 ] ])
      cierre = CierreSesion.find(@sesion.id)
      consulta = CierreSesion.where(sesion_id: @sesion.id)

      assert_equal 60_000, cierre.efectivo_esperado_calculado_centavos
      assert_equal 60_000, consulta.pick(:efectivo_esperado_calculado_centavos)
      assert_equal 60_000, consulta.sum(:efectivo_esperado_calculado_centavos)
      refute CierreSesion.column_names.include?("efectivo_esperado_centavos"), "un solo nombre por cifra"
      refute_respond_to cierre, :efectivo_esperado_centavos
    end
  end

  test "un turno cerrado conserva el esperado y la diferencia guardados aunque después se anule una factura" do
    con_tenant(@empresa) do
      factura = factura!(total: 10_000, pagos: [ [ "efectivo", 10_000 ] ])
      # Cierre (lo hace el frente caja): guarda el calculado del momento, el contado y la diferencia.
      esperado = CierreSesion.find(@sesion.id).efectivo_esperado_calculado_centavos
      @sesion.update!(cerrada_at: Time.current, efectivo_esperado_centavos: esperado, efectivo_contado_centavos: 59_000,
                      diferencia_centavos: 59_000 - esperado)
      # Después del cierre, un supervisor anula la factura del turno.
      factura.update!(estado: "anulada", anulada_at: Time.current, motivo_anulacion: "Error")

      cierre = CierreSesion.find(@sesion.id)
      assert_equal 60_000, cierre.efectivo_esperado_guardado_centavos
      assert_equal(-1_000, cierre.diferencia_centavos)
      assert_equal cierre.diferencia_centavos, cierre.efectivo_contado_centavos - cierre.efectivo_esperado_guardado_centavos,
                   "reporte por cajero: contado − esperado guardado = diferencia guardada"
      assert_equal 50_000, cierre.efectivo_esperado_calculado_centavos, "el calculado sí refleja la anulación"
      assert_equal 60_000, CierreSesion.where(sesion_id: @sesion.id).sum(:efectivo_esperado_guardado_centavos)
    end
  end

  test "v_ventas_diarias y v_notas_credito_diarias agrupan por fecha de Honduras" do
    con_tenant(@empresa) do
      # 23:30 del 4 de diciembre en Honduras = 05:30 UTC del 5.
      noche = Time.utc(2026, 12, 5, 5, 30)
      factura!(total: 1_000, pagos: [ [ "efectivo", 1_000 ] ], creada: noche)
      factura!(total: 2_000, pagos: [ [ "efectivo", 2_000 ] ], creada: Time.utc(2026, 12, 5, 7, 0))
      factura!(tipo: "06", total: 300, pagos: [ [ "efectivo", 300 ] ], creada: Time.utc(2026, 12, 5, 7, 0))

      ventas = VentaDiaria.where(tienda: tiendas(:centro)).order(:fecha).to_a

      assert_equal [ Date.new(2026, 12, 4), Date.new(2026, 12, 5) ], ventas.map(&:fecha)
      assert_equal [ 1_000, 2_000 ], ventas.map(&:total)

      notas = NotaCreditoDiaria.where(tienda: tiendas(:centro)).to_a
      assert_equal [ [ Date.new(2026, 12, 5), 1, 300 ] ], notas.map { |n| [ n.fecha, n.num_notas, n.total ] }
    end
  end

  test "las vistas son de solo lectura y respetan el tenant" do
    con_tenant(empresas(:secundaria)) do
      assert_equal [ sesiones_caja(:segunda_abierta).id ], CierreSesion.pluck(:sesion_id)
      assert_predicate CierreSesion.first, :readonly?
      assert_kind_of Date, CierreSesion.first.fecha
    end
  end

  test "assert_aislado funciona con las vistas, con y sin llave primaria" do
    con_tenant(@empresa) { factura!(total: 1_000, pagos: [ [ "efectivo", 1_000 ] ]) }
    con_tenant(@empresa) { factura!(tipo: "06", total: 100, pagos: [ [ "efectivo", 100 ] ]) }
    @sesion = sesiones_caja(:segunda_abierta)
    con_tenant(empresas(:secundaria)) do
      Factura.create!(tienda: tiendas(:segunda), sesion_caja: @sesion, cai_rango: cai_rangos(:caja_segunda_factura),
                      numero: "000-001-01-00000001", total_centavos: 500, usuario: usuarios(:cajero_segunda),
                      documento: { "correlative" => "x" }, tipo_documento: "01")
      Factura.create!(tienda: tiendas(:segunda), sesion_caja: @sesion, cai_rango: cai_rangos(:caja_segunda_factura),
                      numero: "000-001-06-00000001", total_centavos: 50, usuario: usuarios(:cajero_segunda),
                      documento: { "correlative" => "x" }, tipo_documento: "06")
    end

    [ CierreSesion, VentaDiaria, NotaCreditoDiaria, Factura ].each do |modelo|
      assert_aislado(modelo, propia: @empresa, ajena: empresas(:secundaria))
      assert_aislado(modelo, propia: empresas(:secundaria), ajena: @empresa)
    end
  end
end
