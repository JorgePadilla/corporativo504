# Panel de contabilidad: admin y contador, en empresas con el módulo (activo o pausado).
#   authorize [:contabilidad, :panel], :show?   (:contabilizar? para el botón "Contabilizar ahora")
module Contabilidad
  class PanelPolicy < ApplicationPolicy
    def show? = permite?(:ver_contabilidad) && contabilidad?
    # "Contabilizar ahora" (Contabilidad::Barrido): quien registra partidas, con el módulo activo.
    def contabilizar? = permite?(:registrar_partidas) && contabilidad_activa?
  end
end
