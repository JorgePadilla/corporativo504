# Libro de Ventas del mes (fase 6): los documentos fiscales emitidos (facturas, notas de crédito y de débito), también los
# anulados, con su desglose de ISV. Los mismos datos que el archivo del SAR (Reportes::Sar::ArchivoFacturas).
module Contabilidad
  class LibroVentasController < BaseController
    include MesConsulta
    permitir_formatos :xlsx

    def show
      authorize [ :contabilidad, :libro ], :show?
      @archivo = Reportes::Sar::ArchivoFacturas.new(rango: Reportes::Periodo.mes(mes_consulta), tiendas: tiendas_filtro.map(&:id))
      @documentos = @archivo.documentos
      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "show", filename: "libro-ventas-#{mes_consulta.strftime("%Y-%m")}.xlsx" }
      end
    end
  end
end
