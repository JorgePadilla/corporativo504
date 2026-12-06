# Montos en lempiras escritos en la caja ("500", "1,250.50", "L 85.5") → centavos Integer, sin Float.
# Usa la gramática de Cantidad (punto decimal, comas de miles bien puestas) con hasta 2 decimales.
#
#   Pos::Monto.centavos("1,250.50")  # => 125050
#   Pos::Monto.centavos("L 85.5")    # => 8550
#   Pos::Monto.centavos("")          # => nil
#   Pos::Monto.centavos("1.234")     # Ventas::Error (máximo 2 decimales)
#   Pos::Monto.centavos("99999999999999999999")  # Ventas::Error (pasa de MAXIMO_CENTAVOS)
module Pos::Monto
  # Tope de un monto escrito en la caja: L 1,000,000,000.00. Más que eso es un error de dedo o el escáner en el
  # campo equivocado, y no cabe en las columnas INTEGER de 8 bytes (ActiveModel::RangeError → 500).
  MAXIMO_CENTAVOS = 100_000_000_000

  module_function

  def centavos(texto, campo: "El monto")
    limpio = texto.to_s.strip.sub(/\AL\.?\s*/i, "")
    milesimas = Cantidad.parse(limpio)
    return if milesimas.nil?
    raise Ventas::Error, "#{campo} no puede ser negativo." if milesimas.negative?
    raise Ventas::Error, "#{campo} lleva máximo 2 decimales: #{texto.to_s.strip}." unless (milesimas % 10).zero?
    raise Ventas::Error, "#{campo} pasa del máximo de #{Dinero.lempiras(MAXIMO_CENTAVOS)}." if milesimas / 10 > MAXIMO_CENTAVOS

    milesimas / 10
  rescue ArgumentError
    raise Ventas::Error, "#{campo} no es válido: #{texto.to_s.strip.inspect} (escriba un monto como 500 o 1,250.50)."
  end
end
