# Clientes con RTN (frente pos). En la caja, quien vende (admin, supervisor, cajero) busca un cliente por su RTN
# y, si no existe, lo registra al cobrar. Bodeguero no.
class ClientePolicy < ApplicationPolicy
  def index? = permite?(:vender)
  def show? = permite?(:vender)
  def create? = permite?(:vender)
end
