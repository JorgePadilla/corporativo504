# Montos en lempiras escritos en la caja ("500", "1,250.50", "L 85.5") → centavos Integer, sin Float.
# Lee con Dinero.parse (punto decimal, comas de miles bien puestas, hasta 2 decimales, tope L 1,000,000,000.00)
# y convierte sus rechazos en Ventas::Error con el nombre del campo, para el aviso del cajero.
#
#   Pos::Monto.centavos("1,250.50")  # => 125050
#   Pos::Monto.centavos("L 85.5")    # => 8550
#   Pos::Monto.centavos("")          # => nil
#   Pos::Monto.centavos("1.234")     # Ventas::Error (máximo 2 decimales)
#   Pos::Monto.centavos("99999999999999999999")  # Ventas::Error (pasa de MAXIMO_CENTAVOS)
module Pos::Monto
  # Tope de un monto escrito en la caja: el de Dinero.parse (L 1,000,000,000.00). Más que eso no cabe en las
  # columnas INTEGER de 8 bytes (ActiveModel::RangeError → 500).
  MAXIMO_CENTAVOS = Dinero::MAXIMO_CENTAVOS

  module_function

  def centavos(texto, campo: "El monto")
    Dinero.parse(texto.to_s)
  rescue Dinero::Error => error
    raise Ventas::Error, mensaje(error.motivo, texto.to_s.strip, campo)
  end

  def mensaje(motivo, texto, campo)
    case motivo
    when :negativo then "#{campo} no puede ser negativo."
    when :decimales then "#{campo} lleva máximo 2 decimales: #{texto}."
    when :maximo then "#{campo} pasa del máximo de #{Dinero.lempiras(MAXIMO_CENTAVOS)}."
    else "#{campo} no es válido: #{texto.inspect} (escriba un monto como 500 o 1,250.50)."
    end
  end
  private_class_method :mensaje
end
