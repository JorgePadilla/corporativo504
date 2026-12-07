# Diferencias de caja por cajero (faltantes y sobrantes) de los turnos cerrados en el periodo. HTML, Excel y PDF.
# Usa lo que caja guardó al cerrar (diferencia_centavos), no el esperado calculado en vivo.
module Reportes
  class DiferenciasController < BaseController
    def show
      authorize [ :reportes, :diferencias ], :show?
      @cierre = Cierre.new(periodo: periodo, fecha: fecha, tiendas: tiendas) # solo para el título del periodo
      @diferencias = DiferenciasCaja.new(rango: @cierre.rango, tiendas: tiendas)

      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "show", filename: nombre_archivo("xlsx") }
        format.pdf do
          enviar_pdf Pdf::Diferencias.new(@diferencias, **encabezado_pdf("Diferencias de caja", @cierre.descripcion)),
                     nombre_archivo("pdf")
        end
      end
    end

    private
      def nombre_archivo(extension)
        "diferencias-caja-#{@cierre.periodo}-#{@cierre.fechas.first.iso8601}.#{extension}"
      end
  end
end
