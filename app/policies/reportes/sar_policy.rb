# Exportaciones al SAR (archivo del Art. 53, aviso del Art. 42 y resumen del Art. 38): solo admin (exportar_sar).
# Son obligaciones fiscales: van en todos los planes, sin el módulo reportes.
#   authorize [:reportes, :sar], :show?
module Reportes
  class SarPolicy < ApplicationPolicy
    def show? = permite?(:exportar_sar)
  end
end
