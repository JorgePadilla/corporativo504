# Bancos (fase 4): cuentas bancarias, movimientos (depósitos de caja, liquidación de tarjetas...) y conciliaciones. Los ve
# quien ve la contabilidad; los registra quien tiene gestionar_bancos con el módulo activo.
#   authorize [:contabilidad, :banco], :create?
module Contabilidad
  class BancoPolicy < ApplicationPolicy
    def index? = permite?(:ver_contabilidad) && contabilidad?
    def show? = index?
    def create? = permite?(:gestionar_bancos) && contabilidad_activa?
    def update? = create?
  end
end
