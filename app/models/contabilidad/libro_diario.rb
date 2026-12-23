# Libro Diario (Código de Comercio Art. 430): las partidas contabilizadas del rango en orden de fecha, con sus líneas.
#
#   diario = Contabilidad::LibroDiario.new(desde:, hasta:)
#   diario.partidas   # => [Partida] con lineas y cuentas cargadas
module Contabilidad
  class LibroDiario
    attr_reader :desde, :hasta

    def initialize(desde:, hasta:)
      @desde = desde
      @hasta = hasta
    end

    def partidas
      @partidas ||= Partida.contabilizadas.entre(desde, hasta).en_orden.includes(lineas: %i[cuenta_contable tienda]).to_a
    end

    def total_debe = partidas.sum(&:total_debe)
    def total_haber = partidas.sum(&:total_haber)
  end
end
