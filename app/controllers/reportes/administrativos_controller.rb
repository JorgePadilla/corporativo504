# Reporte administrativo: ventas sin ISV, costo, utilidad, margen, descuentos y gastos de caja chica del periodo,
# por día, producto, categoría y vendedor (Reportes::Administrativo). HTML, Excel y PDF.
module Reportes
  class AdministrativosController < BaseController
    helper_method :categoria, :parametros_filtro

    def show
      authorize [ :reportes, :administrativo ], :show?
      @cierre = Cierre.new(periodo: periodo, fecha: fecha, tiendas: tiendas) # título y rango del periodo
      @reporte = Administrativo.new(rango: @cierre.rango, tiendas: tiendas, categoria: categoria)

      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "show", filename: nombre_archivo("xlsx") }
        format.pdf do
          enviar_pdf Pdf::Administrativo.new(@reporte, **encabezado_pdf("Reporte administrativo", subtitulo)),
                     nombre_archivo("pdf")
        end
      end
    end

    private
      # Solo una categoría que existe en el catálogo de la empresa; otra cosa se ignora (todas).
      def categoria
        @categoria ||= begin
          pedida = params[:categoria].is_a?(String) ? params[:categoria] : nil
          pedida if pedida.present? && Producto.exists?(categoria: pedida)
        end
      end

      def parametros_filtro = categoria ? super.merge(categoria: categoria) : super

      def subtitulo = [ @cierre.descripcion, categoria ].compact.join(" · ")

      def nombre_archivo(extension)
        "reporte-administrativo-#{@cierre.periodo}-#{@cierre.fechas.first.iso8601}.#{extension}"
      end
  end
end
