# Panel de contabilidad: admin y contador, en empresas con el módulo (activo o pausado).
#   authorize [:contabilidad, :panel], :show?
module Contabilidad
  class PanelPolicy < ApplicationPolicy
    def show? = permite?(:ver_contabilidad) && contabilidad?
  end
end
