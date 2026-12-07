# Frente servicios (clínica). La receta de insumos de un servicio se edita con gestionar_productos (admin y bodeguero)
# y el módulo inventario (la receta solo sirve para descontar existencias).
#   authorize RecetaItem, :update?
class RecetaItemPolicy < ApplicationPolicy
  def update? = permite?(:gestionar_productos) && modulo?(:inventario)
end
