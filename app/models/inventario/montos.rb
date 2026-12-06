# Lempiras escritos en un formulario → centavos INTEGER, sin pasar por Float.
# (Dinero solo formatea; mientras la fundación no tenga Dinero.parse, el frente inventario usa esto.)
#
#   Inventario::Montos.centavos("85.50")     # => 8550
#   Inventario::Montos.centavos("L 1,234.5") # => 123450
#   Inventario::Montos.centavos("12")        # => 1200
#   Inventario::Montos.centavos("")          # ArgumentError "Escriba un monto ..."
#   Inventario::Montos.centavos("1.234")     # ArgumentError (máximo 2 decimales)
#   Inventario::Montos.texto(8550)           # => "85.50"  (valor del campo al editar)
module Inventario
  module Montos
    # L opcional; enteros con comas de miles bien puestas o sin comas; 1 o 2 decimales con punto.
    FORMATO = /\A(?:L\.?\s*)?([1-9]\d{0,2}(?:,\d{3})+|\d+|)(?:\.(\d{1,2}))?\z/

    module_function

    def centavos(texto)
      limpio = texto.to_s.strip
      raise ArgumentError, "Escriba un monto en lempiras, por ejemplo 85.50" if limpio.empty?

      coincidencia = FORMATO.match(limpio)
      unless coincidencia && limpio.match?(/\d/)
        raise ArgumentError, "Monto no válido: #{texto.to_s.inspect} (use punto para los centavos: 85.50; máximo 2 decimales)"
      end

      enteros, decimales = coincidencia.captures
      enteros.delete(",").to_i * 100 + decimales.to_s.ljust(2, "0").to_i
    end

    def texto(centavos)
      return "" if centavos.nil?
      raise TypeError, "centavos debe ser Integer, no #{centavos.class}" unless centavos.is_a?(Integer)

      enteros, fraccion = centavos.divmod(100)
      format("%d.%02d", enteros, fraccion)
    end
  end
end
