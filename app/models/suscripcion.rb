# Suscripción de una empresa al SaaS (docs/DECISIONES.md, 7 de diciembre de 2026): control manual. Jorge registra los
# pagos (PagoSuscripcion) y pagado_hasta avanza. Dato de la plataforma: no lleva acts_as_tenant; solo la consola
# plataforma la edita. Montos en centavos de USD.
class Suscripcion < ApplicationRecord
  CICLOS = [ 1, 12 ].freeze

  belongs_to :empresa
  has_many :pagos, -> { order(pagado_el: :desc, id: :desc) }, class_name: "PagoSuscripcion", dependent: :restrict_with_error

  valida_booleano :suspendida_manual
  validates :empresa_id, uniqueness: true
  validates :monto_mensual_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :ciclo_meses, inclusion: { in: CICLOS }
end
