# Art. 42: aviso de documentos no usados (rangos CAI vencidos o dados de baja con números sin usar).
# Pantalla, archivo de texto y Excel.
module Reportes
  module Sar
    class NoUsadosController < Reportes::BaseController
      def show
        authorize [ :reportes, :sar ], :show?
        @aviso = DocumentosNoUsados.new(tiendas: tiendas)

        respond_to do |format|
          format.html
          format.text { enviar_texto @aviso.contenido, @aviso.nombre_archivo }
          format.xlsx { render xlsx: "show", filename: @aviso.nombre_archivo.sub(/\.txt\z/, ".xlsx") }
        end
      end
    end
  end
end
