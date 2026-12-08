# Neto (facturas 01 emitidas − notas de crédito 06 emitidas) por tienda y día del periodo, en centavos.
# Dos consultas agrupadas a las vistas (v_ventas_diarias y v_notas_credito_diarias), sin N+1.
#
#   tabla = Reportes::VentasPorTienda.new(tiendas: [centro, norte], fechas: Reportes::Periodo.fechas(rango))
#   tabla.neto(centro, fecha)    # => centavos de esa tienda ese día
#   tabla.total_dia(fecha)       # => suma de las tiendas ese día
#   tabla.total_tienda(centro)   # => suma del periodo de esa tienda
#   tabla.total                  # => total consolidado (= Reportes::Cierre#neto.total)
#
# Necesita el tenant fijado.
module Reportes
  class VentasPorTienda
    attr_reader :tiendas, :fechas

    def initialize(tiendas:, fechas:)
      @tiendas = tiendas.to_a
      @fechas = fechas
    end

    def neto(tienda, fecha) = netos.fetch([ tienda.id, fecha ], 0)
    def total_dia(fecha) = tiendas.sum { |tienda| neto(tienda, fecha) }
    def total_tienda(tienda) = fechas.sum { |fecha| neto(tienda, fecha) }
    def total = tiendas.sum { |tienda| total_tienda(tienda) }

    private
      def netos
        @netos ||= begin
          ids = tiendas.map(&:id)
          ventas = VentaDiaria.de_tiendas(ids).en_fechas(fechas).total_por_tienda_y_fecha
          notas = NotaCreditoDiaria.de_tiendas(ids).en_fechas(fechas).total_por_tienda_y_fecha
          ventas.merge(notas.transform_values(&:-@)) { |_llave, venta, nota| venta + nota }
        end
      end
  end
end
