# Auxiliar de cuentas por pagar (fase 5): saldo por proveedor y antigüedad según el vencimiento, a hoy.
module Contabilidad
  class CuentasPorPagarController < BaseController
    permitir_formatos :xlsx

    def index
      authorize [ :contabilidad, :cuentas_por_pagar ], :index?
      @al = Reportes::Periodo.hoy
      documentos = DocumentoProveedor.vigentes.includes(:pagos).order(:fecha_documento, :id).to_a
      @antiguedad = Antiguedad.new(documentos, tramos: Antiguedad::VENCIDOS, tercero: ->(d) { d.proveedor_nombre },
                                               dias: ->(d) { (@al - d.vencimiento).to_i }, saldo: ->(d) { d.saldo_centavos })
      respond_to do |format|
        format.html
        format.xlsx { render xlsx: "index", filename: "cuentas-por-pagar-#{@al.iso8601}.xlsx" }
      end
    end
  end
end
