# Libro Diario del rango (HTML, Excel y PDF), detallado o resumido por día y fuente (vista=resumido).
module Contabilidad
  class DiarioController < BaseController
    permitir_formatos :xlsx, :pdf

    def show
      authorize [ :contabilidad, :libro ], :show?
      @vista = params[:vista] == "resumido" ? "resumido" : "detallado"
      @diario = LibroDiario.new(desde:, hasta:)
      @resumen = DiarioResumido.new(desde:, hasta:) if @vista == "resumido"
      respond_to do |format|
        format.html
        format.xlsx { render xlsx: (@resumen ? "resumido" : "show"), filename: "libro-diario-#{"resumido-" if @resumen}#{desde.iso8601}-#{hasta.iso8601}.xlsx" }
        format.pdf { enviar_pdf Pdf::Diario.new(@diario, **encabezado_pdf("Libro Diario")), "libro-diario-#{desde.iso8601}-#{hasta.iso8601}.pdf" }
      end
    end

    private
      def encabezado_pdf(titulo) = super.merge(tienda: "Toda la empresa")
  end
end
