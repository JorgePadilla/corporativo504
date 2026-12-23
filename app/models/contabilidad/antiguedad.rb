# Antigüedad de saldos de un auxiliar (cuentas por pagar o por cobrar): por tercero, cuánto se debe en cada tramo de días.
#
#   Contabilidad::Antiguedad.new(documentos, tramos: Contabilidad::Antiguedad::VENCIDOS, tercero: ->(d) { d.proveedor_nombre },
#                                dias: ->(d) { (al - d.vencimiento).to_i }, saldo: ->(d) { d.saldo_centavos })
#   .filas    # => [Fila(tercero:, documentos:, tramos: [centavos por tramo], total:)] de mayor a menor
#   .totales  # => centavos por tramo
module Contabilidad
  class Antiguedad
    # Días después del vencimiento (cuentas por pagar).
    VENCIDOS = [ [ "Por vencer", ..0 ], [ "1 a 30 días", 1..30 ], [ "31 a 60 días", 31..60 ], [ "61 a 90 días", 61..90 ], [ "Más de 90 días", 91.. ] ].freeze
    # Días desde la fecha del documento (cuentas por cobrar).
    EDAD = [ [ "0 a 30 días", ..30 ], [ "31 a 60 días", 31..60 ], [ "61 a 90 días", 61..90 ], [ "Más de 90 días", 91.. ] ].freeze

    Fila = Data.define(:tercero, :documentos, :tramos, :total)

    attr_reader :tramos

    def initialize(documentos, tramos:, tercero:, dias:, saldo:)
      @documentos = documentos
      @tramos = tramos
      @tercero = tercero
      @dias = dias
      @saldo = saldo
    end

    def titulos = tramos.map(&:first)

    def filas
      @filas ||= @documentos.filter_map { |d| [ d, @saldo.call(d) ] }.reject { |_, saldo| saldo.zero? }
                            .group_by { |d, _| @tercero.call(d) }
                            .map do |tercero, pares|
                              montos = Array.new(tramos.size, 0)
                              pares.each { |d, saldo| montos[indice(@dias.call(d))] += saldo }
                              Fila.new(tercero: tercero, documentos: pares.map(&:first), tramos: montos, total: montos.sum)
                            end.sort_by { |f| -f.total }
    end

    def totales = tramos.each_index.map { |i| filas.sum { |f| f.tramos[i] } }
    def total = filas.sum(&:total)

    private
      def indice(dias) = tramos.index { |_, rango| rango.cover?(dias) } || (tramos.size - 1)
  end
end
