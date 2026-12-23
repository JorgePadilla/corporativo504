# Cuentas por cobrar (fase 6): las ve quien ve la contabilidad o quien cobra abonos (el supervisor, en sus tiendas); abona
# quien tiene registrar_abonos_cliente y registra saldos iniciales quien tiene registrar_partidas, con el módulo activo.
#   authorize [:contabilidad, :cuentas_por_cobrar], :abonar?
module Contabilidad
  class CuentasPorCobrarPolicy < ApplicationPolicy
    def index? = (permite?(:ver_contabilidad) || permite?(:registrar_abonos_cliente)) && contabilidad?
    def show? = index?
    def abonar? = permite?(:registrar_abonos_cliente) && contabilidad_activa?
    def registrar? = permite?(:registrar_partidas) && contabilidad_activa?
  end
end
