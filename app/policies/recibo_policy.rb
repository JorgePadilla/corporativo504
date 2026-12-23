# Recibos sin CAI (frente pos, docs/DECISIONES.md 22 de diciembre de 2026). Permisos vía Permisos:
#   listar, ver, imprimir   quien vende (admin, supervisor, cajero), dentro de las tiendas de su membresía
#   emitir                  quien vende (además Pos::VentaPolicy#create? de la caja)
#   facturar                pendiente, en su tienda y con permiso de vender (la emisión revisa la caja y el turno)
#   anular                  pendiente, en su tienda y con `anular_recibos` (admin y supervisor)
class ReciboPolicy < ApplicationPolicy
  def index? = permite?(:vender)

  def show? = en_su_tienda? && permite?(:vender)
  def imprimir? = show?

  def create? = permite?(:vender)

  def facturar? = show? && record.estado_pendiente?

  def anular? = en_su_tienda? && permite?(:anular_recibos) && record.estado_pendiente?

  class Scope < Scope
    def resolve
      return scope.none unless membresia && Permisos.permite?(membresia.rol, :vender)

      membresia.tienda_id ? scope.where(tienda_id: membresia.tienda_id) : scope
    end
  end

  private
    def en_su_tienda? = record.is_a?(Recibo) && tienda_permitida?(record.tienda_id)
end
