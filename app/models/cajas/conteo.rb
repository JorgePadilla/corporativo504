# Conteo del efectivo de la gaveta por denominación de lempiras (billetes y monedas), en centavos INTEGER.
#
#   conteo = Cajas::Conteo.new({ "50000" => "10", "2000" => "9", "50" => "4" })
#   conteo.valid?          # cantidades enteras, no negativas
#   conteo.total_centavos  # => 518_200
#
# Las llaves son el valor de cada denominación en centavos. El total lo calcula siempre el servidor:
# nunca se confía en una cifra que mande el navegador.
class Cajas::Conteo
  Denominacion = Data.define(:centavos, :etiqueta, :moneda)

  DENOMINACIONES = [
    [ 50_000, "L 500" ], [ 20_000, "L 200" ], [ 10_000, "L 100" ], [ 5_000, "L 50" ], [ 2_000, "L 20" ],
    [ 1_000, "L 10" ], [ 500, "L 5" ], [ 200, "L 2" ], [ 100, "L 1" ],
    [ 50, "50 ¢" ], [ 20, "20 ¢" ], [ 10, "10 ¢" ], [ 5, "5 ¢" ], [ 1, "1 ¢" ]
  ].map { |centavos, etiqueta| Denominacion.new(centavos:, etiqueta:, moneda: centavos < 100) }.freeze

  CANTIDAD_MAXIMA = 100_000

  attr_reader :errores

  def initialize(cantidades = {})
    cantidades = cantidades.to_unsafe_h if cantidades.respond_to?(:to_unsafe_h)
    @texto = (cantidades || {}).to_h.transform_keys(&:to_s)
    @errores = []
    @cantidades = DENOMINACIONES.to_h { |d| [ d.centavos, leer(d) ] }
  end

  def valid? = errores.empty?

  def cantidad(denominacion) = @cantidades.fetch(denominacion.centavos)

  # Lo escrito tal cual (para volver a pintar el formulario con un error).
  def texto(denominacion) = @texto[denominacion.centavos.to_s].to_s

  def subtotal_centavos(denominacion) = cantidad(denominacion) * denominacion.centavos

  def total_centavos = DENOMINACIONES.sum { |d| subtotal_centavos(d) }

  # [denominacion, cantidad, subtotal] de las denominaciones contadas (para la impresión).
  def lineas = DENOMINACIONES.filter_map { |d| [ d, cantidad(d), subtotal_centavos(d) ] if cantidad(d).positive? }

  private
    def leer(denominacion)
      valor = @texto[denominacion.centavos.to_s].to_s.strip
      return 0 if valor.empty?

      if valor.match?(/\A\d+\z/) && valor.to_i <= CANTIDAD_MAXIMA
        valor.to_i
      else
        @errores << "La cantidad de #{denominacion.etiqueta} debe ser un número entero de 0 a #{CANTIDAD_MAXIMA}."
        0
      end
    end
end
