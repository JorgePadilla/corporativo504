require "test_helper"

class CantidadTest < ActiveSupport::TestCase
  test "parse convierte a milésimas" do
    assert_equal 1_500, Cantidad.parse("1.5")
    assert_equal 1_500, Cantidad.parse(" 1.500 ")
    assert_equal 2_000, Cantidad.parse("2")
    assert_equal 2_000, Cantidad.parse(2)
    assert_equal 125, Cantidad.parse("0.125")
    assert_equal 1_234_250, Cantidad.parse("1,234.25")
    assert_equal(-2_000, Cantidad.parse("-2"))
    assert_equal 1_500, Cantidad.parse(BigDecimal("1.5"))
    assert_equal 1_500, Cantidad.parse(Rational(3, 2))
    assert_nil Cantidad.parse("")
    assert_nil Cantidad.parse(nil)
  end

  test "parse rechaza más de 3 decimales, texto y Float" do
    assert_raises(ArgumentError) { Cantidad.parse("1.2345") }
    assert_raises(ArgumentError) { Cantidad.parse("abc") }
    assert_raises(ArgumentError) { Cantidad.parse("1.") }
    assert_raises(ArgumentError) { Cantidad.parse(BigDecimal("0.0001")) }
    assert_raises(TypeError) { Cantidad.parse(1.5) }
  end

  test "formatear" do
    assert_equal "1.5", Cantidad.formatear(1_500)
    assert_equal "2", Cantidad.formatear(2_000)
    assert_equal "0.125", Cantidad.formatear(125)
    assert_equal "1,234.5", Cantidad.formatear(1_234_500)
    assert_equal "-0.75", Cantidad.formatear(-750)
    assert_equal "1.5 LB", Cantidad.formatear(1_500, unidad: "LB")
    assert_equal "—", Cantidad.formatear(nil)
  end

  test "a_rational para invoicehn (nunca Float)" do
    assert_equal Rational(3, 2), Cantidad.a_rational(1_500)
    assert_kind_of Rational, Cantidad.a_rational(1_000)
  end
end
