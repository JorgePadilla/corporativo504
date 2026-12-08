# Frente conteos (llantera, cliente 2). Conteo físico de una bodega con la pistola.
#   contar_inventario (admin, supervisor, bodeguero): abrir, escanear, corregir, cerrar, cancelar y ver el reporte.
#   aplicar_conteo (admin): convertir las diferencias en ajustes de kardex.
# Todo con el módulo inventario y solo en las bodegas que la membresía puede ver (BodegaPolicy::Scope: su tienda y
# con el módulo). El estado (abierto, cerrado...) no lo mira la política: lo validan los servicios de
# Inventario::Conteo, para que un doble envío responda con un aviso y no con un 403.
#   authorize ConteoInventario            # index? / create?
#   authorize conteo, :aplicar?
class ConteoInventarioPolicy < ApplicationPolicy
  def index? = permite?(:contar_inventario) && modulo?(:inventario)
  def create? = index?
  def show? = index? && bodega_permitida?
  def contar? = show?
  def cerrar? = show?
  def cancelar? = show?
  def aplicar? = permite?(:aplicar_conteo) && modulo?(:inventario) && bodega_permitida?

  private
    def bodega_permitida?
      return false unless record.is_a?(ConteoInventario)

      BodegaPolicy::Scope.new(membresia, Bodega).resolve.exists?(id: record.bodega_id)
    end

  public

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(bodega_id: BodegaPolicy::Scope.new(membresia, Bodega).resolve.select(:id))
  end
end
