# Borrador de la declaración mensual del ISV (fase 5): débito fiscal de las ventas − crédito fiscal de las facturas con CAI
# − saldo a favor del mes anterior. Guardarla como presentada la deja fija y pasa el saldo a favor al mes siguiente.
module Contabilidad
  class IsvController < BaseController
    include MesConsulta

    def show
      authorize [ :contabilidad, :cuentas_por_pagar ], :show?
      @borrador = BorradorIsv.new(empresa_contable, mes_consulta)
    end

    def create
      authorize [ :contabilidad, :cuentas_por_pagar ], :presentar_isv?
      BorradorIsv.new(empresa_contable, mes_consulta).presentar!(usuario: Current.usuario)
      redirect_to contabilidad_isv_path(mes: mes_consulta.strftime("%Y-%m")), notice: "Declaración guardada como presentada."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_isv_path(mes: mes_consulta.strftime("%Y-%m")), alert: error.message
    end
  end
end
