# Catálogo de cuentas: lo ven admin y contador; lo cambian con configurar_contabilidad y el módulo activo.
#   authorize [:contabilidad, CuentaContable]
module Contabilidad
  class CuentaContablePolicy < ApplicationPolicy
    def index? = permite?(:ver_contabilidad) && contabilidad?
    def create? = permite?(:configurar_contabilidad) && contabilidad_activa?
    def update? = create?
  end
end
