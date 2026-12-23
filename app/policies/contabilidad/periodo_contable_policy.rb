# Meses contables: los ve quien ve la contabilidad (cerrarlos es de la fase 2).
#   authorize [:contabilidad, PeriodoContable]
module Contabilidad
  class PeriodoContablePolicy < ApplicationPolicy
    def index? = permite?(:ver_contabilidad) && contabilidad?
  end
end
