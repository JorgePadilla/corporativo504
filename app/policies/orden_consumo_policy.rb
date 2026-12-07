# Frente consumo (clínica). Órdenes de consumo interno: registrarlas, listarlas y verlas es registrar_consumo
# (admin y bodeguero) con el módulo inventario, como MovimientoInventarioPolicy#consumo?.
# El Scope limita a las órdenes de las bodegas que la membresía ve (BodegaPolicy::Scope, activas o no).
#   authorize OrdenConsumo            # listado
#   authorize orden                   # detalle (además, policy_scope(OrdenConsumo).find: otra bodega → 404)
class OrdenConsumoPolicy < ApplicationPolicy
  def index? = permite?(:registrar_consumo) && modulo?(:inventario)
  def show? = index?
  def create? = index?

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(bodega_id: BodegaPolicy::Scope.new(membresia, Bodega).resolve.select(:id))
  end
end
