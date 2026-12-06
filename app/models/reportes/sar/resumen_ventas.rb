# Resumen de ventas para el SAR (Art. 38 reformado: quien emite en papel térmico entrega resúmenes de ventas cuando
# el SAR los pide). Por periodo, en hora de Honduras: facturas emitidas, anuladas, notas de crédito, totales por
# tarifa y el neto (emitidas − notas de crédito). Montos en centavos, tal como se guardaron en cada documento.
#
#   resumen = Reportes::Sar::ResumenVentas.new(rango: Reportes::Periodo.mes(fecha), tiendas:)
#   resumen.emitidas.total, resumen.anuladas.documentos, resumen.notas_credito.isv15, resumen.neto.total
module Reportes
  module Sar
    class ResumenVentas
      PREFIJO = Arel.sql("substr(facturas.numero, 1, 10)")
      SUMAS_SERIE = [
        PREFIJO, Arel.sql("MIN(facturas.numero)"), Arel.sql("MAX(facturas.numero)"), Arel.sql("COUNT(*)"),
        Arel.sql("SUM(CASE WHEN facturas.estado = 'anulada' THEN 1 ELSE 0 END)"),
        Arel.sql("COALESCE(SUM(CASE WHEN facturas.estado = 'emitida' THEN facturas.total_centavos END), 0)")
      ].freeze

      # Un punto de emisión y tipo de documento ("000-001-01"): primer y último número del periodo.
      Serie = Data.define(:identificador, :primero, :ultimo, :documentos, :anulados, :total_emitido) do
        def tipo_documento = identificador.split("-").last
      end

      attr_reader :rango, :tiendas

      def initialize(rango:, tiendas:)
        @rango = rango
        @tiendas = tiendas
      end

      def facturas = Factura.where(tienda_id: tiendas, created_at: rango)

      def emitidas = @emitidas ||= Totales.de_facturas(facturas.factura.emitida)
      def anuladas = @anuladas ||= Totales.de_facturas(facturas.factura.anulada)
      def notas_credito = @notas_credito ||= Totales.de_facturas(facturas.nota_credito.emitida)
      def notas_credito_anuladas = @notas_credito_anuladas ||= Totales.de_facturas(facturas.nota_credito.anulada)
      def neto = emitidas - notas_credito

      def numeros_anulados = @numeros_anulados ||= facturas.anulada.order(:numero).pluck(:numero)

      def series
        @series ||= facturas.group(PREFIJO).order(PREFIJO).pluck(*SUMAS_SERIE).map { |fila| Serie.new(*fila) }
      end

      def nombre_archivo(fecha, extension) = "SAR-Art38-resumen-ventas-#{fecha.strftime("%Y-%m")}.#{extension}"
    end
  end
end
