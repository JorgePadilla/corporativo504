# Cierres diario, semanal y mensual (y sus exportaciones Excel/PDF): admin y supervisor (ver_reportes y ver_ventas),
# en tiendas con el módulo reportes.
#   authorize [:reportes, :cierre], :show?
module Reportes
  class CierrePolicy < ApplicationPolicy
    def show? = permite?(:ver_reportes) && permite?(:ver_ventas) && modulo?(:reportes)
  end
end
