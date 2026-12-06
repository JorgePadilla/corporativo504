# Exportaciones al SAR (solo admin, exportar_sar): resumen del mes y enlaces a los tres archivos.
module Reportes
  module Sar
    class InicioController < Reportes::BaseController
      def show
        authorize [ :reportes, :sar ], :show?
        @rango = Periodo.mes(fecha)
        @documentos = ArchivoFacturas.new(rango: @rango, tiendas: tiendas)
        @no_usados = DocumentosNoUsados.new(tiendas: tiendas)
        @resumen = ResumenVentas.new(rango: @rango, tiendas: tiendas)
      end
    end
  end
end
