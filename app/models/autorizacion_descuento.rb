# Quién autorizó el descuento de una factura que pasó del límite sin autorización (Ventas::LimiteDescuento).
# Una por factura. La factura es un documento fiscal que no cambia después de emitida: la autorización va aparte.
# La crea Ventas::Cobrar en la misma transacción que la factura.
class AutorizacionDescuento < ApplicationRecord
  acts_as_tenant :empresa

  belongs_to :factura
  belongs_to :autorizado_por, class_name: "Usuario"
  belongs_to :usuario # quien cobró

  validates :porcentaje, numericality: { only_integer: true, in: 0..100 }
  validates :factura_id, uniqueness: true
  validate :factura_de_la_empresa

  private
    def factura_de_la_empresa
      errors.add(:factura, :invalid) if factura && factura.empresa_id != empresa_id
    end
end
