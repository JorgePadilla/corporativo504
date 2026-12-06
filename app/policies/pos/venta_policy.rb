# Pantalla de venta y cobro de una caja (frente pos). El registro es la Caja:
#   authorize caja, :show?, policy_class: Pos::VentaPolicy
#
#   index?   escoger caja: quien puede vender (admin, supervisor, cajero)
#   show?    vender en la caja: su tienda está entre las de la membresía y, si la caja tiene sesión abierta, es la
#            del propio usuario, salvo que pueda operar las cajas de la tienda (admin, supervisor). Un cajero no
#            vende en el turno de otro cajero (su caja, docs/DECISIONES.md).
#   create?  cobrar: lo mismo y además la caja tiene sesión abierta.
class Pos::VentaPolicy < ApplicationPolicy
  def index? = permite?(:vender)

  def show? = permite?(:vender) && record.is_a?(Caja) && tienda_permitida?(record.tienda_id) && turno_permitido?

  def create? = show? && sesion.present?

  private
    def sesion = record.sesion_abierta

    def turno_permitido?
      sesion.nil? || sesion.usuario_id == usuario&.id || permite?(:operar_cajas_tienda)
    end
end
