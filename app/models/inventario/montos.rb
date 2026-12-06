# Lempiras escritos en un formulario → centavos INTEGER, sin pasar por Float. Lee con Dinero.parse; el tope lo pone
# Inventario::Limites (más bajo, con su propio mensaje), por eso aquí va sin el de Dinero (maximo: nil).
#
#   Inventario::Montos.centavos("85.50")     # => 8550
#   Inventario::Montos.centavos("L 1,234.5") # => 123450
#   Inventario::Montos.centavos("12")        # => 1200
#   Inventario::Montos.centavos("")          # ArgumentError "Escriba un monto ..."
#   Inventario::Montos.centavos("1.234")     # ArgumentError (máximo 2 decimales)
#   Inventario::Montos.texto(8550)           # => "85.50"  (valor del campo al editar)
module Inventario
  module Montos
    module_function

    def centavos(texto)
      limpio = texto.to_s.strip
      raise ArgumentError, "Escriba un monto en lempiras, por ejemplo 85.50" if limpio.empty?

      Dinero.parse(limpio, maximo: nil) || raise(Dinero::Error.new("vacío", motivo: :formato))
    rescue Dinero::Error
      raise ArgumentError, "Monto no válido: #{texto.to_s.inspect} (use punto para los centavos: 85.50; máximo 2 decimales)"
    end

    def texto(centavos)
      return "" if centavos.nil?
      raise TypeError, "centavos debe ser Integer, no #{centavos.class}" unless centavos.is_a?(Integer)

      enteros, fraccion = centavos.divmod(100)
      format("%d.%02d", enteros, fraccion)
    end
  end
end
