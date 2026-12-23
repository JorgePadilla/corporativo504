# Montos que el formulario manda como texto en lempiras ("1,250.00") y la tabla guarda en centavos INTEGER.
#
#   class MovimientoBancario < ApplicationRecord
#     include MontosEnTexto
#     montos_en_texto :monto, :comision      # monto= / monto (texto) ↔ monto_centavos
#   end
#
# Un texto inválido no lanza: deja el mensaje de Dinero.parse como error de validación del campo.
module MontosEnTexto
  extend ActiveSupport::Concern

  included do
    validate :montos_en_texto_validos
  end

  class_methods do
    def montos_en_texto(*campos)
      campos.each do |campo|
        define_method(campo) do
          texto = @textos_de_monto.to_h[campo]
          next texto unless texto.nil?

          centavos = public_send(:"#{campo}_centavos").to_i
          centavos.zero? ? "" : Reportes::Formato.decimal(centavos)
        end

        define_method(:"#{campo}=") do |texto|
          @errores_de_monto&.delete(campo)
          (@textos_de_monto ||= {})[campo] = texto.to_s
          public_send(:"#{campo}_centavos=", Dinero.parse(texto.to_s) || 0)
        rescue Dinero::Error => error
          (@errores_de_monto ||= {})[campo] = error.message
        end
      end
    end
  end

  private
    def montos_en_texto_validos
      @errores_de_monto&.each { |campo, mensaje| errors.add(campo, mensaje) }
    end
end
