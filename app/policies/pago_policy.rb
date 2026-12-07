# Pagos de una venta (frente pos). Se crean solo al cobrar (Ventas::Cobrar): quien vende (admin, supervisor,
# cajero). Ver un pago es ver su factura: sigue a FacturaPolicy (cajero, solo los de sus turnos).
class PagoPolicy < ApplicationPolicy
  def create? = permite?(:vender)

  def show? = record.is_a?(Pago) && FacturaPolicy.new(membresia, record.factura).show?
end
