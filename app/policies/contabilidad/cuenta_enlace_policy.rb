# Cuentas de enlace y categorías de gasto: verlas (ver_contabilidad) y cambiarlas (configurar_contabilidad).
#   authorize [:contabilidad, CuentaEnlace]
module Contabilidad
  class CuentaEnlacePolicy < ApplicationPolicy
    def index? = permite?(:ver_contabilidad) && contabilidad?
    def update? = permite?(:configurar_contabilidad) && contabilidad_activa?
  end
end
