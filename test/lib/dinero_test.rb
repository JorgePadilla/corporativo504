require "test_helper"

class DineroTest < ActiveSupport::TestCase
  test "dólares (consola plataforma)" do
    assert_equal [ "US$ 75.95", "US$ 1,250.00", "-US$ 0.05", "—" ],
                 [ Dinero.dolares(7_595), Dinero.dolares(125_000), Dinero.dolares(-5), Dinero.dolares(nil) ]
  end

  test "lempiras" do
    assert_equal "L 85.50", Dinero.lempiras(8_550)
    assert_equal "L 0.05", Dinero.lempiras(5)
    assert_equal "L 0.00", Dinero.lempiras(0)
    assert_equal "L 1,234.56", Dinero.lempiras(123_456)
    assert_equal "L 1,000,000.00", Dinero.lempiras(100_000_000)
    assert_equal "-L 12.00", Dinero.lempiras(-1_200)
    assert_equal "—", Dinero.lempiras(nil)
  end

  test "solo enteros" do
    assert_raises(TypeError) { Dinero.lempiras(85.5) }
    assert_raises(TypeError) { Dinero.lempiras("8550") }
  end

  test "parse: lempiras escritos → centavos Integer, sin Float" do
    {
      "85.50" => 8_550, "85.5" => 8_550, "85" => 8_500, "0" => 0, "0.05" => 5, ".5" => 50, " 12.30 " => 1_230,
      "1,234.50" => 123_450, "1,234,567.89" => 123_456_789, "1234567" => 123_456_700, "L 85.5" => 8_550,
      "L85" => 8_500, "L. 1,000" => 100_000, "l 3" => 300, "12.300" => 1_230, "-0" => 0,
      "1,000,000,000.00" => Dinero::MAXIMO_CENTAVOS
    }.each do |texto, centavos|
      resultado = Dinero.parse(texto)
      assert_equal centavos, resultado, texto
      assert_kind_of Integer, resultado, texto
    end
  end

  test "parse: vacío es nil" do
    [ nil, "", "   ", "L", "L. " ].each { |texto| assert_nil Dinero.parse(texto), texto.inspect }
  end

  test "parse: rechaza basura con Dinero::Error (ArgumentError) y su motivo" do
    {
      "abc" => :formato, "1,5" => :formato, "12,34" => :formato, "1,2,3" => :formato, "01,234" => :formato,
      "1 000" => :formato, "+5" => :formato, "5-" => :formato, "1.2.3" => :formato, "." => :formato, "-" => :formato,
      "1e3" => :formato, "0x10" => :formato, "L L 5" => :formato, "١٢" => :formato,
      "1.234" => :decimales, "1.2345" => :decimales, "0.001" => :decimales,
      "-5" => :negativo, "-0.01" => :negativo,
      "1,000,000,000.01" => :maximo, "99999999999999999999" => :maximo
    }.each do |texto, motivo|
      error = assert_raises(Dinero::Error, texto) { Dinero.parse(texto) }
      assert_kind_of ArgumentError, error
      assert_equal motivo, error.motivo, texto
    end
  end

  test "parse: mensajes en español para el usuario, con el texto acortado" do
    assert_equal 'Monto no válido: "1,5" (escriba un monto como 500 o 1,250.50; los centavos van con punto y la coma ' \
                 "solo separa miles)", assert_raises(Dinero::Error) { Dinero.parse("1,5") }.message
    assert_equal 'El monto lleva máximo 2 decimales: "1.234"', assert_raises(Dinero::Error) { Dinero.parse("1.234") }.message
    assert_equal 'El monto no puede ser negativo: "-5"', assert_raises(Dinero::Error) { Dinero.parse("-5") }.message
    assert_equal "El monto pasa del máximo de L 1,000,000,000.00", assert_raises(Dinero::Error) { Dinero.parse("2,000,000,000") }.message
    assert_operator assert_raises(Dinero::Error) { Dinero.parse("x" * 5_000) }.message.length, :<, 200
  end

  test "parse: tope propio o sin tope" do
    assert_equal 200_000_000_000, Dinero.parse("2,000,000,000", maximo: nil)
    assert_equal 100, Dinero.parse("1", maximo: 100)
    assert_equal :maximo, assert_raises(Dinero::Error) { Dinero.parse("1.01", maximo: 100) }.motivo
  end

  test "parse: solo texto" do
    assert_raises(TypeError) { Dinero.parse(85.5) }
    assert_raises(TypeError) { Dinero.parse(85) }
    assert_raises(TypeError) { Dinero.parse(BigDecimal("85.5")) }
  end

  test "Pos::Monto e Inventario::Montos leen con Dinero.parse y conservan sus avisos" do
    assert_equal 125_050, Pos::Monto.centavos("1,250.50")
    assert_nil Pos::Monto.centavos("")
    assert_equal Dinero::MAXIMO_CENTAVOS, Pos::Monto::MAXIMO_CENTAVOS
    {
      "-5" => "El efectivo no puede ser negativo.",
      "1.234" => "El efectivo lleva máximo 2 decimales: 1.234.",
      "2,000,000,000" => "El efectivo pasa del máximo de L 1,000,000,000.00.",
      "1,5" => 'El efectivo no es válido: "1,5" (escriba un monto como 500 o 1,250.50).'
    }.each do |texto, mensaje|
      assert_equal mensaje, assert_raises(Ventas::Error) { Pos::Monto.centavos(texto, campo: "El efectivo") }.message
    end

    assert_equal 123_456, Inventario::Montos.centavos("L 1,234.56")
    # Sin el tope de Dinero: el de Inventario::Limites (más bajo) da su propio mensaje.
    assert_equal 200_000_000_000, Inventario::Montos.centavos("2,000,000,000")
    assert_raises(ArgumentError) { Inventario::Montos.centavos("L") }
    error = assert_raises(ArgumentError) { Inventario::Montos.centavos("1.234") }
    refute_kind_of Dinero::Error, error
  end
end
