# Libro de Inventarios y Balances (Código de Comercio Art. 430) a la fecha de corte "hasta": inventario valorizado de
# cada tienda, Balance General y Estado de Resultados del ejercicio. HTML, Excel y PDF (el PDF es el libro para imprimir).
module Contabilidad
  class InventariosBalancesController < BaseController
    permitir_formatos :xlsx, :pdf

    def show
      authorize [ :contabilidad, :libro ], :show?
      @libro = LibroInventarios.new(fecha: hasta)
      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "show", filename: "inventarios-y-balances-#{hasta.iso8601}.xlsx" }
        format.pdf do
          enviar_pdf Pdf::LibroInventarios.new(@libro, **encabezado_pdf("Libro de Inventarios y Balances").merge(tienda: "Toda la empresa", subtitulo: "Al #{Reportes::Formato.fecha(hasta)}")),
                     "inventarios-y-balances-#{hasta.iso8601}.pdf"
        end
      end
    end
  end
end
