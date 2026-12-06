require "test_helper"

class Reportes::FormatoYTotalesTest < ActiveSupport::TestCase
  test "decimal escribe centavos como lempiras con punto, sin float" do
    assert_equal "1234.56", Reportes::Formato.decimal(123_456)
    assert_equal "0.05", Reportes::Formato.decimal(5)
    assert_equal "-12.00", Reportes::Formato.decimal(-1_200)
    assert_equal "0.00", Reportes::Formato.decimal(0)
    assert_raises(TypeError) { Reportes::Formato.decimal(12.5) }
    assert_raises(TypeError) { Reportes::Formato.decimal(nil) }
  end

  test "campo limpia el separador y los saltos de línea de los archivos del SAR" do
    assert_equal "Pulpería / Centro Sur", Reportes::Formato.campo(" Pulpería | Centro\r\nSur ")
    assert_equal "", Reportes::Formato.campo(nil)
  end

  test "fechas y horas en hora de Honduras" do
    instante = Time.utc(2026, 12, 6, 3, 15) # 5 de diciembre 21:15 en Tegucigalpa
    assert_equal "05/12/2026 21:15", Reportes::Formato.fecha_hora(instante)
    assert_equal "05/12/2026", Reportes::Formato.fecha(Date.new(2026, 12, 5))
    assert_match(/9:15 p\. m\./, Reportes::Formato.hora(instante))
  end

  test "Totales suma y resta por tarifa" do
    ventas = Reportes::Totales.new(documentos: 3, exento: 100, exonerado: 0, gravado15: 1_000, gravado18: 500, isv15: 150,
                                   isv18: 90, descuentos: 10, total: 1_840)
    notas = Reportes::Totales.new(documentos: 1, exento: 0, exonerado: 0, gravado15: 200, gravado18: 0, isv15: 30,
                                  isv18: 0, descuentos: 0, total: 230)

    neto = ventas - notas
    assert_equal 1_610, neto.total
    assert_equal 800, neto.gravado15
    assert_equal 210, neto.isv
    assert_equal ventas, neto + notas
    assert Reportes::Totales.cero.vacio?
  end

  test "las sumas de facturas cuentan cero sin documentos" do
    con_tenant(empresas(:principal)) do
      assert_equal Reportes::Totales.cero, Reportes::Totales.de_facturas(Factura.where(id: -1))
      assert_equal Reportes::Totales.cero, VentaDiaria.en_fechas(Date.new(2001, 1, 1)..Date.new(2001, 1, 2)).totales
    end
  end
end
