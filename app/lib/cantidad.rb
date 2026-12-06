# Cantidades en milésimas INTEGER (1.5 lb = 1500). Nunca float: invoicehn rechaza Float.
#
#   Cantidad.parse("1.5")       # => 1500
#   Cantidad.parse("1,234.25")  # => 1234250   (coma = separador de miles, solo en grupos de 3)
#   Cantidad.parse("-2")        # => -2000      (ajustes negativos)
#   Cantidad.parse(".5")        # => 500
#   Cantidad.parse("")          # => nil
#   Cantidad.parse("1.2345")    # ArgumentError: más de 3 decimales (no se redondea en silencio)
#   Cantidad.parse("1,5")       # ArgumentError: la coma solo agrupa miles; decimales con punto
#   Cantidad.parse("1 5")       # ArgumentError: sin espacios dentro del número
#   Cantidad.parse("abc")       # ArgumentError
#   Cantidad.parse(1.5)         # TypeError: Float no
#
# Gramática del texto (después de quitar espacios a los lados):
#   -?  ( [1-9]\d{0,2}(,\d{3})+  |  \d+  |  nada )  ( .\d{1,3} )?      con al menos un dígito
#
#   Cantidad.formatear(1500)    # => "1.5"  (solo Integer: TypeError con Float, como Dinero)
#   Cantidad.formatear(2000)    # => "2"
#   Cantidad.formatear(1234500) # => "1,234.5"
#   Cantidad.formatear(1500, unidad: "LB") # => "1.5 LB"
#   Cantidad.a_rational(1500)   # => (3/2)  para Invoicehn::LineItem quantity:
module Cantidad
  ESCALA = 1000
  # Enteros: con comas de miles bien puestas ("1,234,567"), sin comas ("1234567") o vacíos (".5").
  FORMATO = /\A(-)?([1-9]\d{0,2}(?:,\d{3})+|\d+|)(?:\.(\d{1,3}))?\z/

  module_function

  def parse(valor)
    case valor
    when nil then nil
    when Integer then valor * ESCALA
    when Float then raise TypeError, "Cantidad no acepta Float (use String, Integer, BigDecimal o Rational)"
    when BigDecimal, Rational then exacta(valor)
    else parse_texto(valor.to_s)
    end
  end

  def formatear(milesimas, unidad: nil)
    return "—" if milesimas.nil?
    raise TypeError, "Cantidad.formatear recibe milésimas Integer, no #{milesimas.class}" unless milesimas.is_a?(Integer)

    signo = milesimas.negative? ? "-" : ""
    enteros, fraccion = milesimas.abs.divmod(ESCALA)
    texto = enteros.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
    texto += ".#{format("%03d", fraccion).sub(/0+\z/, "")}" if fraccion.positive?
    [ "#{signo}#{texto}", unidad.presence ].compact.join(" ")
  end

  def a_rational(milesimas) = Rational(milesimas, ESCALA)

  def parse_texto(texto)
    limpio = texto.strip
    return nil if limpio.empty?

    coincidencia = FORMATO.match(limpio)
    raise ArgumentError, error_de_texto(texto, limpio) unless coincidencia && limpio.match?(/\d/)

    signo, enteros, decimales = coincidencia.captures
    milesimas = enteros.delete(",").to_i * ESCALA + decimales.to_s.ljust(3, "0").to_i
    signo ? -milesimas : milesimas
  end

  def error_de_texto(texto, limpio)
    motivo =
      if limpio.match?(/\s/) then "sin espacios dentro del número"
      elsif limpio.include?(",")
        "la coma solo separa miles en grupos de 3 (1,234.5); para decimales use punto: 1.5"
      elsif limpio.match?(/\.\d{4,}\z/) then "máximo 3 decimales"
      elsif limpio.start_with?("+") then "sin el signo +"
      else "escriba un número como 2, 1.5 o 1,234.5"
      end
    "Cantidad no válida: #{texto.inspect} (#{motivo})"
  end

  def exacta(valor)
    milesimas = valor * ESCALA
    raise ArgumentError, "Cantidad con más de 3 decimales: #{valor}" unless milesimas == milesimas.to_i

    milesimas.to_i
  end
  private_class_method :parse_texto, :error_de_texto, :exacta
end
