# Art. 53 num. 5: archivo de texto con los documentos fiscales del mes (facturas, notas de crédito y débito).
module Reportes
  module Sar
    class DocumentosController < Reportes::BaseController
      self.modulo_requerido = nil # obligación fiscal: todas las tiendas, en todos los planes

      def show
        authorize [ :reportes, :sar ], :show?
        @archivo = ArchivoFacturas.new(rango: Periodo.mes(fecha), tiendas: tiendas)

        respond_to do |format|
          format.html { redirect_to reportes_sar_root_path(parametros_filtro.except(:periodo)) }
          format.text { enviar_texto @archivo.contenido, @archivo.nombre_archivo(fecha) }
        end
      end
    end
  end
end
