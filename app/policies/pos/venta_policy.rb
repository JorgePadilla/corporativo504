# Pantalla de venta y cobro de una caja (frente pos). El registro es la Caja:
#   authorize caja, :show?, policy_class: Pos::VentaPolicy
#
#   index?   escoger caja: quien puede vender (admin, supervisor, cajero)
#   show?    vender en la caja: su tienda está entre las de la membresía y, si la caja tiene sesión abierta, es la
#            del propio usuario, salvo que pueda operar las cajas de la tienda (admin, supervisor). Un cajero no
#            vende en el turno de otro cajero (su caja, docs/DECISIONES.md).
#   create?  cobrar: lo mismo y además la caja tiene sesión abierta.
#   vender_con_turno?(sesion)  show? con la sesión abierta ya cargada (escoger caja carga las de todas las cajas en
#            una consulta y no vuelve a buscarla por caja).
#   demo?    impresión del ticket demo de entrenamiento (Pos::DemoTicket): lo mismo que show? y además la tienda
#            de la caja tiene el módulo demo activo (lo activa la consola plataforma).
class Pos::VentaPolicy < ApplicationPolicy
  def index? = permite?(:vender)

  def show? = permite?(:vender) && record.is_a?(Caja) && vender_con_turno?(sesion)

  def create? = show? && sesion.present?

  def demo? = show? && record.is_a?(Caja) && record.tienda.modulo?(:demo)

  def vender_con_turno?(sesion_abierta)
    permite?(:vender) && record.is_a?(Caja) && tienda_permitida?(record.tienda_id) && turno_permitido?(sesion_abierta)
  end

  private
    def sesion = record.sesion_abierta

    def turno_permitido?(sesion_abierta)
      sesion_abierta.nil? || sesion_abierta.usuario_id == usuario&.id || permite?(:operar_cajas_tienda)
    end
end
