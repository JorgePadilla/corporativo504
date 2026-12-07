# Etiquetas de productos (frente inventario): admin, supervisor y bodeguero (imprimir_etiquetas). Sin registro:
#   authorize :etiqueta, :imprimir?
class EtiquetaPolicy < ApplicationPolicy
  def imprimir? = permite?(:imprimir_etiquetas)
end
