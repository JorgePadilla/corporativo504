# Libros (Diario, Mayor, Balanza de comprobación) y sus exportaciones: admin y contador, con el módulo.
#   authorize [:contabilidad, :libro], :show?
module Contabilidad
  class LibroPolicy < ApplicationPolicy
    def show? = permite?(:ver_contabilidad) && contabilidad?
  end
end
