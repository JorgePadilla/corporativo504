# Balance General a la fecha "hasta" (HTML, Excel y PDF): activo, pasivo y patrimonio, con el resultado del ejercicio
# en curso mientras no se cierre. Es de toda la empresa (por tienda puede no cuadrar). nivel: profundidad del catálogo.
module Contabilidad
  class BalanceController < BaseController
    permitir_formatos :xlsx, :pdf

    def show
      authorize [ :contabilidad, :libro ], :show?
      @balance = BalanceGeneral.new(fecha: hasta, nivel: nivel_filtro)
      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "show", filename: "balance-general-#{hasta.iso8601}.xlsx" }
        format.pdf do
          enviar_pdf Pdf::BalanceGeneral.new(@balance, **encabezado_pdf("Balance General").merge(tienda: "Toda la empresa", subtitulo: "Al #{Reportes::Formato.fecha(hasta)}")),
                     "balance-general-#{hasta.iso8601}.pdf"
        end
      end
    end
  end
end
