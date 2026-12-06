require "test_helper"

class Reportes::PeriodoTest < ActiveSupport::TestCase
  test "día en hora de Honduras como rango UTC con fin exclusivo" do
    rango = Reportes::Periodo.dia(Date.new(2026, 12, 5))

    assert_equal Time.utc(2026, 12, 5, 6), rango.begin
    assert_equal Time.utc(2026, 12, 6, 6), rango.end
    assert_predicate rango, :exclude_end?
    assert_equal "UTC", rango.begin.zone
  end

  test "la semana va de lunes a domingo" do
    rango = Reportes::Periodo.semana(Date.new(2026, 12, 5)) # sábado

    assert_equal Time.utc(2026, 11, 30, 6), rango.begin       # lunes 30 de noviembre
    assert_equal Time.utc(2026, 12, 7, 6), rango.end          # lunes 7 de diciembre
    assert_equal Reportes::Periodo.semana(Date.new(2026, 11, 30)), Reportes::Periodo.semana(Date.new(2026, 12, 6))
  end

  test "mes" do
    rango = Reportes::Periodo.mes(Date.new(2026, 12, 15))

    assert_equal Time.utc(2026, 12, 1, 6), rango.begin
    assert_equal Time.utc(2027, 1, 1, 6), rango.end
  end

  test "las 23:30 de Honduras caen en ese día, no en el siguiente" do
    noche = Time.utc(2026, 12, 6, 5, 30) # 23:30 del 5 en Tegucigalpa

    assert Reportes::Periodo.dia(Date.new(2026, 12, 5)).cover?(noche)
    refute Reportes::Periodo.dia(Date.new(2026, 12, 6)).cover?(noche)
    refute Reportes::Periodo.dia(Date.new(2026, 12, 5)).cover?(Time.utc(2026, 12, 6, 6)), "el fin es exclusivo"
  end

  test "fechas de Honduras del rango (para las vistas)" do
    assert_equal Date.new(2026, 11, 30)..Date.new(2026, 12, 6),
                 Reportes::Periodo.fechas(Reportes::Periodo.semana(Date.new(2026, 12, 2)))
    assert_equal Date.new(2026, 12, 5)..Date.new(2026, 12, 5), Reportes::Periodo.fechas(Reportes::Periodo.dia(Date.new(2026, 12, 5)))
  end

  test "sirve para consultar facturas por created_at" do
    con_tenant(empresas(:principal)) do
      assert_equal 0, Factura.where(created_at: Reportes::Periodo.mes).count
    end
  end

  # QA (riesgo): un Time UTC se tomaba por su fecha UTC (to_date), no por la de Honduras.
  test "un instante se pasa a hora de Honduras antes de escoger el día" do
    instante = Time.utc(2026, 12, 6, 3, 0) # 21:00 del 5 de diciembre en Tegucigalpa
    esperado = Reportes::Periodo.dia(Date.new(2026, 12, 5))

    [ instante, instante.to_datetime, instante.in_time_zone("UTC"), instante.in_time_zone ].each do |valor|
      assert_equal esperado, Reportes::Periodo.dia(valor), "Periodo.dia(#{valor.inspect})"
      assert Reportes::Periodo.dia(valor).cover?(instante)
    end
    assert_equal Reportes::Periodo.semana(Date.new(2026, 12, 5)), Reportes::Periodo.semana(Time.utc(2026, 12, 7, 5, 59))
    assert_equal Reportes::Periodo.mes(Date.new(2026, 11, 30)), Reportes::Periodo.mes(Time.utc(2026, 12, 1, 5, 0))
    assert_equal Reportes::Periodo.dia(Date.new(2026, 12, 5)), Reportes::Periodo.dia("2026-12-05")
  end
end
