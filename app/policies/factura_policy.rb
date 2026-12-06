# Facturas y notas de crédito (frente fiscal). Matriz de docs/DECISIONES.md vía Permisos:
#   emitir (vender)          admin, supervisor, cajero
#   ver todas (ver_facturas) admin, supervisor
#   ver / reimprimir propias cajero: solo las de sus sesiones de caja (reimprimir_facturas_propias)
#   anular                   admin, supervisor (solo una emitida y sin notas de crédito emitidas)
#   nota de crédito          admin, supervisor (solo sobre una factura 01 emitida)
# Siempre dentro de las tiendas de la membresía.
class FacturaPolicy < ApplicationPolicy
  def index? = permite?(:ver_facturas) || permite?(:reimprimir_facturas_propias)

  def show? = en_su_tienda? && (permite?(:ver_facturas) || (permite?(:reimprimir_facturas_propias) && propia?))
  def imprimir? = show?

  def create? = permite?(:vender)

  # Una factura con notas de crédito emitidas no se anula (DECISIONES: la anulación es para facturas con
  # errores): devolvería otra vez el stock y el dinero que la nota ya devolvió. Primero se anula la nota.
  def anular? = en_su_tienda? && permite?(:anular_facturas) && record.emitida? && !record.con_notas_emitidas?

  def nota_credito? = en_su_tienda? && permite?(:emitir_notas_credito) && record.factura? && record.emitida?

  # Pantalla para escoger la factura de la nota de crédito (sin registro): authorize Factura, :notas_credito?
  def notas_credito? = permite?(:emitir_notas_credito)

  class Scope < Scope
    def resolve
      return scope.none if membresia.nil?

      base = membresia.tienda_id ? scope.where(tienda_id: membresia.tienda_id) : scope
      if Permisos.permite?(membresia.rol, :ver_facturas)
        base
      elsif Permisos.permite?(membresia.rol, :reimprimir_facturas_propias)
        base.where(sesion_caja_id: SesionCaja.where(usuario_id: membresia.usuario_id).select(:id))
      else
        scope.none
      end
    end
  end

  private
    def en_su_tienda? = record.is_a?(Factura) && tienda_permitida?(record.tienda_id)
    def propia? = record.sesion_caja&.usuario_id == usuario&.id
end
