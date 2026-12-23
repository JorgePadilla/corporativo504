# PDF del Estado de Resultados (Contabilidad::EstadoResultados), con sus tres columnas.
module Contabilidad
  module Pdf
    class EstadoResultados < Reportes::Pdf::Documento
      include Estados

      def initialize(estado, **encabezado)
        super(**encabezado)
        @estado = estado
      end

      private
        def cuerpo(pdf)
          er = @estado
          columnas = er.columnas.map { |c| "#{c.titulo}\n#{Reportes::Formato.fecha(c.desde)} – #{Reportes::Formato.fecha(c.hasta)}" }
          estado(pdf, er.secciones, columnas,
                 resumen: [ [ "Utilidad bruta (ingresos − costos)", er.utilidad_bruta ], [ "Utilidad (pérdida) neta", er.utilidad_neta ] ])
          parrafo pdf, "No incluye la partida de cierre del ejercicio.", size: 8, color: TENUE
        end
    end
  end
end
