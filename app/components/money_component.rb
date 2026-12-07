# Monto en lempiras con cifras tabulares.  render MoneyComponent.new(centavos: 8550)  => "L 85.50"
# signo: true colorea negativos en rojo (faltantes) y positivos en verde (sobrantes).
# Va en tablas y texto pequeño: el verde es emerald-700 (#047857, 5.5:1 sobre blanco), no text-exito (#059669,
# 3.8:1, solo para texto grande o íconos; docs/DECISIONES.md). El rojo text-error (#DC2626) da 4.8:1 sobre blanco.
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
      elsif @centavos.positive? then "text-emerald-700"
      end
    end
end
