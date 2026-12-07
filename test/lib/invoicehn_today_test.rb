require "test_helper"

# config/initializers/invoicehn.rb: la fecha fiscal de invoicehn es la de Honduras (Date.current), no la de la zona
# del proceso. Con TZ=Asia/Tokyo, a las 9:00 p. m. del 5 de diciembre en Honduras el proceso ya está en el 6.
class InvoicehnTodayTest < ActiveSupport::TestCase
  NOCHE_EN_HONDURAS = Time.utc(2026, 12, 6, 3, 0) # 5 dic 21:00 en Tegucigalpa (UTC-6); 6 dic 12:00 en Tokio

  def con_tz(zona)
    anterior = ENV["TZ"]
    ENV["TZ"] = zona
    yield
  ensure
    ENV["TZ"] = anterior
  end

  test "Invoicehn.today es la fecha de Honduras aunque el proceso esté en otra zona" do
    con_tz("Asia/Tokyo") do
      travel_to(NOCHE_EN_HONDURAS) do
        assert_equal Date.new(2026, 12, 6), Date.today, "la prueba necesita que el proceso ya esté en otro día"
        assert_equal Date.new(2026, 12, 5), Invoicehn.today
      end
    end
  end

  test "un CAI con fecha límite de hoy en Honduras sigue vigente por la noche aunque en la zona del proceso ya sea mañana" do
    autorizacion = Invoicehn::Authorization.new(
      cai: cai_rangos(:caja1_factura).cai,
      range_start: "000-001-01-00000001", range_end: "000-001-01-00000500", limit_date: Date.new(2026, 12, 5)
    )

    con_tz("Asia/Tokyo") do
      travel_to(NOCHE_EN_HONDURAS) do
        refute autorizacion.expired?
        assert_equal 0, autorizacion.days_remaining
      end
    end
  end

  test "el reloj configurado es Date.current" do
    travel_to(NOCHE_EN_HONDURAS) { assert_equal Date.current, Invoicehn.today }
  end
end
