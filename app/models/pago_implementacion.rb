# Un abono a la implementación pactada (Suscripcion#implementacion_centavos), que registra el usuario plataforma. Un pago
# único es un abono por el total. Dato de la plataforma: no lleva acts_as_tenant. Montos en centavos de lempiras.
class PagoImplementacion < ApplicationRecord
  belongs_to :suscripcion
  belongs_to :empresa
  belongs_to :registrado_por, class_name: "Usuario", optional: true

  validates :monto_centavos, numericality: { only_integer: true, greater_than: 0 }
  validates :metodo, inclusion: { in: PagoSuscripcion::METODOS }
  validates :pagado_el, presence: true
  validates :referencia, length: { maximum: 120 }
  validate :misma_empresa_que_la_suscripcion

  private
    def misma_empresa_que_la_suscripcion
      errors.add(:empresa, "no es la de la suscripción") if suscripcion && empresa_id != suscripcion.empresa_id
    end
end
