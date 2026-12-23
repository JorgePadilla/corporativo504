# Meses contables: los ve quien ve la contabilidad; los cierra quien tiene cerrar_periodos (admin y contador) y los
# reabre solo el admin (reabrir_periodos), con el módulo activo.
#   authorize [:contabilidad, periodo], :cerrar?
module Contabilidad
  class PeriodoContablePolicy < ApplicationPolicy
    def index? = permite?(:ver_contabilidad) && contabilidad?
    def cerrar? = permite?(:cerrar_periodos) && contabilidad_activa?
    def reabrir? = permite?(:reabrir_periodos) && contabilidad_activa?
  end
end
