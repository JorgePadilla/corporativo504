# Política "sin registro" de la fundación: qué frentes ve cada rol en el menú y en las páginas de relleno.
#   authorize :navegacion, :pos?      policy(:navegacion).inventario?
class NavegacionPolicy < ApplicationPolicy
  def panel? = permite?(:ver_panel)
  def pos? = permite?(:vender)
  def caja? = permite?(:operar_caja_propia)
  def inventario? = permite?(:ver_productos)
  def fiscal? = permite?(:ver_facturas)
  def reportes? = permite?(:ver_reportes)
  def admin? = permite?(:configurar_empresa)
  def plataforma? = super
end
