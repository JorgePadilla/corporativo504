# Frente caja-chica. Caja chica por tienda (docs/DECISIONES.md, "Llantera, cliente 2"):
#   usar_caja_chica         (admin, supervisor)  ver el saldo y los movimientos, registrar gastos y reposiciones
#   administrar_caja_chica  (admin)              crear la caja chica, cambiar el fondo y registrar ajustes
# Siempre de una tienda en Current.tiendas_permitidas: un supervisor limitado a una tienda no ve la de otra.
#
#   authorize CajaChica               # index? / create? (sin registro)
#   authorize caja_chica, :gasto?     # :reponer?, :ajustar?, :comprobante?
class CajaChicaPolicy < ApplicationPolicy
  def index? = permite?(:usar_caja_chica)

  def show? = index? && de_tienda_permitida?

  # Crear: record es la clase (el botón) o una CajaChica nueva con su tienda (el formulario).
  def create?
    return false unless permite?(:administrar_caja_chica)

    record.is_a?(CajaChica) ? de_tienda_permitida? : true
  end

  def update? = permite?(:administrar_caja_chica) && de_tienda_permitida?

  # Gastos y reposiciones: solo en una caja chica activa.
  def gasto? = show? && record.activa?
  def reponer? = gasto?

  # El ajuste (con signo) corrige el saldo después de contar el efectivo: solo el admin.
  def ajustar? = update? && record.activa?

  def comprobante? = show?

  private
    def de_tienda_permitida? = record.is_a?(CajaChica) && record.tienda_id.present? && tienda_permitida?(record.tienda_id)

  public

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless membresia && Permisos.permite?(membresia.rol, :usar_caja_chica)

      membresia.tienda_id ? scope.where(tienda_id: membresia.tienda_id) : scope.all
    end
  end
end
