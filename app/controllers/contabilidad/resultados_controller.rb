# Estado de Resultados del rango (HTML, Excel y PDF), con el período anterior y el acumulado del año para comparar; de
# toda la empresa o de una tienda (centro de costo). nivel: hasta qué profundidad del catálogo se muestran las cuentas.
module Contabilidad
  class ResultadosController < BaseController
    permitir_formatos :xlsx, :pdf

    def show
      authorize [ :contabilidad, :libro ], :show?
      @estado = EstadoResultados.new(desde:, hasta:, tienda: tienda_filtro, nivel: nivel_filtro)
      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "show", filename: "estado-de-resultados-#{desde.iso8601}-#{hasta.iso8601}.xlsx" }
        format.pdf do
          enviar_pdf Pdf::EstadoResultados.new(@estado, **encabezado_pdf("Estado de Resultados")),
                     "estado-de-resultados-#{desde.iso8601}-#{hasta.iso8601}.pdf"
        end
      end
    end
  end
end
