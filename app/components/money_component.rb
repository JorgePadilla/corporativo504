# Monto en lempiras con cifras tabulares.  render MoneyComponent.new(centavos: 8550)  => "L 85.50"
# signo: true colorea negativos en rojo (faltantes) y positivos en verde (sobrantes).
class MoneyComponent < ApplicationComponent
  def initialize(centavos:, signo: false, clase: nil)
    @centavos = centavos
    @signo = signo
    @clase = clase
  end

  def call
    tag.span(lempiras(@centavos), class: [ "cifra whitespace-nowrap", color, @clase ].compact.join(" "))
  end

  private
    def color
      return unless @signo && @centavos

      if @centavos.negative? then "text-error"
      elsif @centavos.positive? then "text-exito"
      end
    end
end
