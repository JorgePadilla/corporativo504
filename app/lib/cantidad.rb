# Cantidades en milésimas INTEGER (1.5 lb = 1500). Nunca float: invoicehn rechaza Float.
#
#   Cantidad.parse("1.5")       # => 1500
#   Cantidad.parse("1,234.25")  # => 1234250   (coma = separador de miles)
#   Cantidad.parse("-2")        # => -2000      (ajustes negativos)
#   Cantidad.parse("")          # => nil
#   Cantidad.parse("1.2345")    # ArgumentError: más de 3 decimales (no se redondea en silencio)
#   Cantidad.parse("abc")       # ArgumentError
#   Cantidad.parse(1.5)         # TypeError: Float no
#
#   Cantidad.formatear(1500)    # => "1.5"
#   Cantidad.formatear(2000)    # => "2"
#   Cantidad.formatear(1234500) # => "1,234.5"
#   Cantidad.formatear(1500, unidad: "LB") # => "1.5 LB"
#   Cantidad.a_rational(1500)   # => (3/2)  para Invoicehn::LineItem quantity:
module Cantidad
  ESCALA = 1000
  FORMATO = /\A(-)?(\d+)(?:\.(\d{1,3}))?\z/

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

    signo = milesimas.negative? ? "-" : ""
    enteros, fraccion = milesimas.abs.divmod(ESCALA)
    texto = enteros.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
    texto += ".#{format("%03d", fraccion).sub(/0+\z/, "")}" if fraccion.positive?
    [ "#{signo}#{texto}", unidad.presence ].compact.join(" ")
  end

  def a_rational(milesimas) = Rational(milesimas, ESCALA)

  def parse_texto(texto)
    limpio = texto.strip.delete(", ")
    return nil if limpio.empty?

    coincidencia = FORMATO.match(limpio) or raise ArgumentError, "Cantidad no válida: #{texto.inspect} (máximo 3 decimales)"
    signo, enteros, decimales = coincidencia.captures
    milesimas = enteros.to_i * ESCALA + decimales.to_s.ljust(3, "0").to_i
    signo ? -milesimas : milesimas
  end

  def exacta(valor)
    milesimas = valor * ESCALA
    raise ArgumentError, "Cantidad con más de 3 decimales: #{valor}" unless milesimas == milesimas.to_i

    milesimas.to_i
  end
  private_class_method :parse_texto, :exacta
end
