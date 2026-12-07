require "test_helper"

# Code 128 propio. Los valores de "Wikipedia" (arranque B, verificador 88) son el ejemplo de la norma;
# los símbolos generados se comprobaron con un lector real (zbar) al escribir el generador.
class Etiquetas::Code128Test < ActiveSupport::TestCase
  test "cada patrón suma 11 módulos y la parada 13" do
    assert_equal 107, Etiquetas::Code128::PATRONES.size
    Etiquetas::Code128::PATRONES.each_with_index do |patron, valor|
      assert_equal (valor == Etiquetas::Code128::PARADA ? 13 : 11), patron.chars.sum(&:to_i), "valor #{valor}"
    end
    assert_equal Etiquetas::Code128::PATRONES.size, Etiquetas::Code128::PATRONES.uniq.size
  end

  test "Wikipedia: subconjunto B con verificador 88" do
    codigo = Etiquetas::Code128.new("Wikipedia")
    refute codigo.subconjunto_c?
    assert_equal [ 104, 55, 73, 75, 73, 80, 69, 68, 73, 65, 88, 106 ], codigo.valores
  end

  test "solo dígitos y largo par: subconjunto C, dos dígitos por símbolo" do
    codigo = Etiquetas::Code128.new("74210000000170")
    assert codigo.subconjunto_c?
    assert_equal [ 105, 74, 21, 0, 0, 0, 1, 70, 99, 106 ], codigo.valores
    refute Etiquetas::Code128.new("12345").subconjunto_c? # largo impar: B
    refute Etiquetas::Code128.new("12").subconjunto_c?    # muy corto: B
  end

  test "el SVG lleva una barra por cada ancho par y la zona libre" do
    codigo = Etiquetas::Code128.new("LL2055516MI")
    svg = codigo.svg
    assert_equal codigo.anchos.each_slice(2).count, svg.scan("<rect x=").size
    assert_equal codigo.anchos.sum + 20, codigo.modulos
    assert_includes svg, %(viewBox="0 0 #{codigo.modulos} 50")
    assert_includes svg, %(<rect x="10" y="0")
  end

  test "rechaza ñ, tildes y el código vacío con un mensaje claro" do
    error = assert_raises(Etiquetas::Code128::CaracterNoValido) { Etiquetas::Code128.new("PIÑA-1") }
    assert_match "«Ñ»", error.message
    assert_raises(Etiquetas::Code128::CaracterNoValido) { Etiquetas::Code128.new("") }
  end

  test "escapa el código en el aria-label" do
    assert_includes Etiquetas::Code128.new(%(A"<b>)).svg, "A&quot;&lt;b&gt;"
  end
end
