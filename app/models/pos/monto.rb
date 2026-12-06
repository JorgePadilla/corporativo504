# Montos en lempiras escritos en la caja ("500", "1,250.50", "L 85.5") → centavos Integer, sin Float.
# Usa la gramática de Cantidad (punto decimal, comas de miles bien puestas) con hasta 2 decimales.
#
#   Pos::Monto.centavos("1,250.50")  # => 125050
#   Pos::Monto.centavos("L 85.5")    # => 8550
#   Pos::Monto.centavos("")          # => nil
#   Pos::Monto.centavos("1.234")     # Ventas::Error (máximo 2 decimales)
module Pos::Monto
  module_function

  def centavos(texto, campo: "El monto")
    limpio = texto.to_s.strip.sub(/\AL\.?\s*/i, "")
    milesimas = Cantidad.parse(limpio)
    return if milesimas.nil?
    raise Ventas::Error, "#{campo} no puede ser negativo." if milesimas.negative?
    raise Ventas::Error, "#{campo} lleva máximo 2 decimales: #{texto.to_s.strip}." unless (milesimas % 10).zero?

    milesimas / 10
  rescue ArgumentError
    raise Ventas::Error, "#{campo} no es válido: #{texto.to_s.strip.inspect} (escriba un monto como 500 o 1,250.50)."
  end
end
