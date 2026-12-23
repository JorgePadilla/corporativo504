# Balanza de comprobación del rango (HTML, Excel y PDF), de toda la empresa o de una tienda.
module Contabilidad
  class BalanzaController < BaseController
    permitir_formatos :xlsx, :pdf

    def show
      authorize [ :contabilidad, :libro ], :show?
      @balanza = Balanza.new(desde:, hasta:, tienda: tienda_filtro)
      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "show", filename: "balanza-#{desde.iso8601}-#{hasta.iso8601}.xlsx" }
        format.pdf { enviar_pdf Pdf::Balanza.new(@balanza, **encabezado_pdf("Balanza de comprobación")), "balanza-#{desde.iso8601}-#{hasta.iso8601}.pdf" }
      end
    end
  end
end
