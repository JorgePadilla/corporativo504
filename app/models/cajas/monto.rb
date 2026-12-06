# Monto escrito por el usuario (fondo inicial, entradas y salidas) a centavos INTEGER, sin pasar por float.
#
#   Cajas::Monto.parse("1,500.00") # => 150_000
#   Cajas::Monto.parse("L 85.5")   # => 8_550
#   Cajas::Monto.parse(".50")      # => 50
#   Cajas::Monto.parse("")         # => nil
#   Cajas::Monto.parse("1,5")      # => ArgumentError (la coma no es decimal)
#
# Mismas reglas de escritura que Cantidad.parse: comas de miles bien puestas, punto decimal (hasta 2 decimales).
module Cajas::Monto
  FORMATO = /\A(?:(?<enteros>[1-9]\d{0,2}(?:,\d{3})+|\d+)(?:\.(?<decimales>\d{1,2}))?|\.(?<solo_decimales>\d{1,2}))\z/

  module_function

  def parse(texto)
    raise TypeError, "Use texto, no Float" if texto.is_a?(Float)

    limpio = texto.to_s.strip.sub(/\AL\s*/i, "")
    return nil if limpio.empty?

    coincidencia = FORMATO.match(limpio) or raise ArgumentError, mensaje(texto)
    enteros = coincidencia[:enteros].to_s.delete(",").to_i
    decimales = (coincidencia[:decimales] || coincidencia[:solo_decimales] || "0").ljust(2, "0").to_i
    (enteros * 100) + decimales
  end

  def mensaje(texto)
    "El monto #{texto.to_s.strip.inspect} no es válido: escriba solo números, con punto decimal " \
      "y hasta dos decimales (por ejemplo 1,500.00)."
  end
end
