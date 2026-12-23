# "Mi PIN de autorización" (frente pos): el admin o supervisor de la empresa activa pone o cambia su propio PIN, con
# el que autoriza en la caja de otro un descuento que pasa del límite (Ventas::LimiteDescuento).
#   authorize [:pos, :pin], :update?
class Pos::PinPolicy < ApplicationPolicy
  def show? = permite?(:autorizar_descuentos)
  def update? = show?
end
