# PDF del resumen de ventas para el SAR (Art. 38), Reportes::Sar::ResumenVentas.
module Reportes
  module Pdf
    class ResumenVentas < Documento
      def initialize(resumen, **encabezado)
        super(**encabezado)
        @resumen = resumen
      end

      private
        def cuerpo(pdf)
          r = @resumen
          seccion pdf, "Documentos del periodo"
          tabla pdf, [ "Concepto", "Documentos", "Total" ], [
            [ "Facturas emitidas", r.emitidas.documentos, dinero(r.emitidas.total) ],
            [ "Facturas anuladas", r.anuladas.documentos, dinero(r.anuladas.total) ],
            [ "Notas de crédito emitidas", r.notas_credito.documentos, dinero(r.notas_credito.total) ],
            [ "Notas de crédito anuladas", r.notas_credito_anuladas.documentos, dinero(r.notas_credito_anuladas.total) ],
            [ "Ventas netas (emitidas menos notas de crédito)", "", dinero(r.neto.total) ]
          ], derecha: [ 1, 2 ], negrita_ultima: true

          seccion pdf, "Totales por tarifa"
          tabla pdf, [ "Tarifa", "Facturas emitidas", "Notas de crédito", "Neto" ],
                Formato::TARIFAS.map { |etiqueta, campo|
                  [ etiqueta, dinero(r.emitidas.public_send(campo)), dinero(r.notas_credito.public_send(campo)),
                    dinero(r.neto.public_send(campo)) ]
                }, derecha: [ 1, 2, 3 ], negrita_ultima: true

          seccion pdf, "Numeración por punto de emisión"
          tabla pdf, [ "Serie", "Primer número", "Último número", "Documentos", "Anulados", "Total emitido" ],
                r.series.map { |s|
                  [ s.identificador, s.primero, s.ultimo, s.documentos, s.anulados, dinero(s.total_emitido) ]
                }, derecha: [ 3, 4, 5 ]

          return if r.numeros_anulados.empty?

          seccion pdf, "Números anulados"
          parrafo pdf, r.numeros_anulados.join(", "), size: 9
        end
    end
  end
end
