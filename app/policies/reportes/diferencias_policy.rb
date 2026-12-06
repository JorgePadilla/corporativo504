# Diferencias de caja por cajero (faltantes y sobrantes guardados al cerrar): admin y supervisor.
#   authorize [:reportes, :diferencias], :show?
module Reportes
  class DiferenciasPolicy < ApplicationPolicy
    def show? = permite?(:ver_reportes) && permite?(:ver_ventas)
  end
end
