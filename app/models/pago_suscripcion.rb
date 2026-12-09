# Un pago de la suscripción (transferencia, depósito...) que registra el usuario plataforma. Cubre `meses` meses.
# Dato de la plataforma: no lleva acts_as_tenant. Montos en centavos de USD.
class PagoSuscripcion < ApplicationRecord
  METODOS = %w[transferencia deposito efectivo otro].freeze

  belongs_to :suscripcion
  belongs_to :empresa
  belongs_to :registrado_por, class_name: "Usuario", optional: true

  validates :monto_centavos, numericality: { only_integer: true, greater_than: 0 }
  validates :meses, numericality: { only_integer: true, in: 1..24 }
  validates :metodo, inclusion: { in: METODOS }
  validates :pagado_el, presence: true
  validates :referencia, length: { maximum: 120 }
  validate :misma_empresa_que_la_suscripcion

  private
    def misma_empresa_que_la_suscripcion
      errors.add(:empresa, "no es la de la suscripción") if suscripcion && empresa_id != suscripcion.empresa_id
    end
end
