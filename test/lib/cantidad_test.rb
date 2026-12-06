require "test_helper"

class CantidadTest < ActiveSupport::TestCase
  test "parse convierte a milésimas" do
    assert_equal 1_500, Cantidad.parse("1.5")
    assert_equal 1_500, Cantidad.parse(" 1.500 ")
    assert_equal 2_000, Cantidad.parse("2")
    assert_equal 2_000, Cantidad.parse(2)
    assert_equal 125, Cantidad.parse("0.125")
    assert_equal 1_234_250, Cantidad.parse("1,234.25")
    assert_equal 1_234_000, Cantidad.parse("1,234")
    assert_equal 1_234_567_000, Cantidad.parse("1,234,567")
    assert_equal 1_234_000, Cantidad.parse("1234")
    assert_equal 500, Cantidad.parse(".5")
    assert_equal(-500, Cantidad.parse("-.5"))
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

  # QA: antes las comas y los espacios se borraban en cualquier lugar ("1,5" se leía como 15).
  test "la coma solo separa miles en grupos de 3; para decimales, punto" do
    [ "1,5", "12,34", "1,2,3", "0,500", "1234,567", "1,23", "1,2345" ].each do |texto|
      error = assert_raises(ArgumentError, "#{texto.inspect} debía rechazarse") { Cantidad.parse(texto) }
      assert_includes error.message, texto.inspect
      assert_includes error.message, "use punto: 1.5"
    end
  end

  test "sin espacios dentro del número" do
    [ "1 5", "1 234", "1, 234", "- 2" ].each do |texto|
      error = assert_raises(ArgumentError, "#{texto.inspect} debía rechazarse") { Cantidad.parse(texto) }
      assert_includes error.message, "sin espacios"
    end
  end

  test "mensajes claros para cada error" do
    assert_match(/máximo 3 decimales/, assert_raises(ArgumentError) { Cantidad.parse("1.2345") }.message)
    assert_match(/sin el signo \+/, assert_raises(ArgumentError) { Cantidad.parse("+1") }.message)
    [ "abc", "1.", ".", "-", "1.5.2", "--1" ].each do |texto|
      assert_match(/escriba un número como 2, 1.5 o 1,234.5/, assert_raises(ArgumentError) { Cantidad.parse(texto) }.message)
    end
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

  test "formatear solo acepta Integer (como Dinero)" do
    assert_raises(TypeError) { Cantidad.formatear(1.5) }
    assert_raises(TypeError) { Cantidad.formatear("1500") }
    assert_raises(TypeError) { Cantidad.formatear(BigDecimal("1500")) }
  end

  test "a_rational para invoicehn (nunca Float)" do
    assert_equal Rational(3, 2), Cantidad.a_rational(1_500)
    assert_kind_of Rational, Cantidad.a_rational(1_000)
  end
end
