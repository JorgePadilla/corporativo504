# Reporte administrativo (costo, utilidad y margen): admin y contador (ver_utilidad), con el módulo reportes.
# El supervisor ve ventas pero no costos ni utilidad.
#   authorize [:reportes, :administrativo], :show?
module Reportes
  class AdministrativoPolicy < ApplicationPolicy
    def show? = permite?(:ver_utilidad) && permite?(:ver_ventas) && modulo?(:reportes)
  end
end
