# Frente caja. Turnos de caja (docs/DECISIONES.md, "Permisos por rol"):
#   cajero      abre una caja libre de su tienda y opera solo SUS turnos (los que abrió él)
#   supervisor  abre, opera y cierra cualquier caja de su tienda; aprueba diferencias de cierre de OTROS
#   admin       lo mismo en todas las tiendas (membresía sin tienda)
#   bodeguero   nada
#   contador    nada (no opera_caja_propia)
# El cuadre completo (ventas, esperado) solo con ver_ventas; sin ese permiso el conteo es "a ciegas".
class SesionCajaPolicy < ApplicationPolicy
  def index? = permite?(:operar_caja_propia)

  # Abrir: record es un SesionCaja nuevo con su caja.
  def create? = permite?(:operar_caja_propia) && record.caja.present? && tienda_permitida?(record.caja.tienda_id)

  def show? = operar?
  def cerrar? = operar?
  def imprimir? = operar?

  # Nadie aprueba la diferencia de su propio turno (ni el admin): otro con el permiso tiene que revisarla.
  def aprobar? = permite?(:aprobar_diferencias_cierre) && de_tienda_permitida? && record.usuario_id != membresia.usuario_id

  # Cifras de ventas y efectivo esperado en el cuadre.
  def ver_cuadre? = permite?(:ver_ventas)

  private
    def de_tienda_permitida? = record.caja.present? && tienda_permitida?(record.caja.tienda_id)

    def operar?
      return false unless de_tienda_permitida?

      permite?(:operar_cajas_tienda) || (permite?(:operar_caja_propia) && record.usuario_id == membresia.usuario_id)
    end

  public

  class Scope < Scope
    def resolve
      rol = membresia&.rol
      return scope.none if rol.nil?

      relacion = membresia.tienda_id ? scope.joins(:caja).where(cajas: { tienda_id: membresia.tienda_id }) : scope.all
      if Permisos.permite?(rol, :operar_cajas_tienda)
        relacion
      elsif Permisos.permite?(rol, :operar_caja_propia)
        relacion.where(usuario_id: membresia.usuario_id)
      else
        scope.none
      end
    end
  end
end
