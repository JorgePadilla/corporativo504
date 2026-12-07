# Cierre diario, semanal (lunes a domingo) y mensual, en hora de Honduras. HTML, Excel y PDF.
module Reportes
  class CierresController < BaseController
    def show
      authorize [ :reportes, :cierre ], :show?
      @cierre = Cierre.new(periodo: periodo, fecha: fecha, tiendas: tiendas)

      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "show", filename: nombre_archivo("xlsx") }
        format.pdf do
          enviar_pdf Pdf::Cierre.new(@cierre, **encabezado_pdf(@cierre.titulo, @cierre.descripcion)), nombre_archivo("pdf")
        end
      end
    end

    private
      def nombre_archivo(extension)
        "cierre-#{@cierre.periodo}-#{@cierre.fechas.first.iso8601}.#{extension}"
      end
  end
end
