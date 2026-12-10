# Cotizaciones / proformas (frente pos). Permisos vía Permisos:
#   crear, listar, ver e imprimir  admin, supervisor, cajero (`vender`), dentro de las tiendas de su membresía
#   cancelar                       abierta, en su tienda, y propia del usuario o con `operar_cajas_tienda`
class CotizacionPolicy < ApplicationPolicy
  def index? = permite?(:vender)

  def show? = en_su_tienda? && permite?(:vender)
  def imprimir? = show?

  def create? = permite?(:vender)

  def cancelar?
    en_su_tienda? && permite?(:vender) && record.estado_abierta? &&
      (permite?(:operar_cajas_tienda) || record.usuario_id == usuario&.id)
  end

  class Scope < Scope
    def resolve
      return scope.none unless membresia && Permisos.permite?(membresia.rol, :vender)

      membresia.tienda_id ? scope.where(tienda_id: membresia.tienda_id) : scope
    end
  end

  private
    def en_su_tienda? = record.is_a?(Cotizacion) && tienda_permitida?(record.tienda_id)
end
