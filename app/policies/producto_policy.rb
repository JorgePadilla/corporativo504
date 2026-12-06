# Frente inventario. Catálogo: todos los roles ven productos y precios (ver_productos);
# crear y editar es gestionar_productos (admin y bodeguero). Costo y existencias solo con ver_inventario.
class ProductoPolicy < ApplicationPolicy
  def index? = permite?(:ver_productos)
  def show? = index?
  def create? = permite?(:gestionar_productos)
  def update? = create?

  # Costo promedio, valor del inventario y existencias (el cajero ve solo productos y precios).
  def ver_costos? = permite?(:ver_inventario)
  def ver_existencias? = permite?(:ver_inventario)
end
