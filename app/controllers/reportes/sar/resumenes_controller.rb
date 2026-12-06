# Art. 38: resumen de ventas del mes (emitidas, anuladas, notas de crédito y totales por tarifa). Pantalla, PDF y Excel.
module Reportes
  module Sar
    class ResumenesController < Reportes::BaseController
      self.modulo_requerido = nil # obligación fiscal: todas las tiendas, en todos los planes

      def show
        authorize [ :reportes, :sar ], :show?
        @rango = Periodo.mes(fecha)
        @resumen = ResumenVentas.new(rango: @rango, tiendas: tiendas)
        @descripcion = I18n.l(fecha, format: "%B de %Y").upcase_first

        respond_to do |format|
          format.html
          format.xlsx { render xlsx: "show", filename: @resumen.nombre_archivo(fecha, "xlsx") }
          format.pdf do
            enviar_pdf Pdf::ResumenVentas.new(@resumen, **encabezado_pdf("Resumen de ventas (Art. 38)", @descripcion)),
                       @resumen.nombre_archivo(fecha, "pdf")
          end
        end
      end
    end
  end
end
