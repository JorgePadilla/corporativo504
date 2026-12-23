# Libro de Compras del mes (fase 5): los documentos de proveedores con su base, ISV y total. ?vista=dmc: la base para la
# Declaración Mensual de Compras (DMC) del SAR, solo facturas con CAI (formato a validar con el contador o el SAR).
module Contabilidad
  class LibroComprasController < BaseController
    include MesConsulta
    permitir_formatos :xlsx

    def show
      authorize [ :contabilidad, :cuentas_por_pagar ], :show?
      @dmc = params[:vista] == "dmc"
      documentos = DocumentoProveedor.vigentes.where(de_apertura: false).del_mes(mes_consulta)
      documentos = documentos.comprobante_factura_cai if @dmc
      @documentos = documentos.order(:fecha_documento, :id).includes(:categoria_gasto).to_a
      respond_to do |format|
        format.html
        format.xlsx do
          render xlsx: (@dmc ? "dmc" : "show"), filename: "#{@dmc ? "base-dmc" : "libro-compras"}-#{mes_consulta.strftime("%Y-%m")}.xlsx"
        end
      end
    end
  end
end
