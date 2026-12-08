# Frente inventario. Catálogo: todos los roles ven productos y precios (ver_productos);
# crear y editar es gestionar_productos (admin y bodeguero). Costo y existencias solo con ver_inventario y el módulo
# inventario (el catálogo va en todos los planes: sin él no se vende).
class ProductoPolicy < ApplicationPolicy
  def index? = permite?(:ver_productos)
  def show? = index?
  def create? = permite?(:gestionar_productos)
  def update? = create?

  # Importar productos desde un CSV (crea, actualiza y registra la existencia inicial): solo el admin.
  def importar? = create? && permite?(:importar_productos)

  # Costo promedio, valor del inventario y existencias (el cajero ve solo productos y precios).
  def ver_costos? = permite?(:ver_inventario) && modulo?(:inventario)
  def ver_existencias? = ver_costos?
end
