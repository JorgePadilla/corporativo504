# Proveedores (fase 5): documentos de compra y gasto, sus pagos, el auxiliar de cuentas por pagar, el Libro de Compras y el
# borrador del ISV. Los ve quien ve la contabilidad; registra documentos quien tiene registrar_documentos_proveedor y pagos
# quien tiene registrar_pagos_proveedor, con el módulo activo. Guardar la declaración del ISV como presentada: cerrar_periodos.
#   authorize [:contabilidad, :cuentas_por_pagar], :registrar?
module Contabilidad
  class CuentasPorPagarPolicy < ApplicationPolicy
    def index? = permite?(:ver_contabilidad) && contabilidad?
    def show? = index?
    def registrar? = permite?(:registrar_documentos_proveedor) && contabilidad_activa?
    def pagar? = permite?(:registrar_pagos_proveedor) && contabilidad_activa?
    def presentar_isv? = permite?(:cerrar_periodos) && contabilidad_activa?
  end
end
