# Suscripción de una empresa al SaaS (docs/DECISIONES.md, 7 de diciembre de 2026): control manual. Jorge registra los
# pagos (PagoSuscripcion) y pagado_hasta avanza. Dato de la plataforma: no lleva acts_as_tenant; solo la consola
# plataforma la edita. Mensualidad en centavos de USD; la implementación pactada y sus abonos (PagoImplementacion),
# en centavos de lempiras. Las monedas no se mezclan.
class Suscripcion < ApplicationRecord
  CICLOS = [ 1, 12 ].freeze

  belongs_to :empresa
  has_many :pagos, -> { order(pagado_el: :desc, id: :desc) }, class_name: "PagoSuscripcion", dependent: :restrict_with_error
  has_many :pagos_implementacion, -> { order(pagado_el: :desc, id: :desc) }, class_name: "PagoImplementacion",
                                                                              dependent: :restrict_with_error

  valida_booleano :suspendida_manual
  validates :empresa_id, uniqueness: true
  validates :monto_mensual_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :ciclo_meses, inclusion: { in: CICLOS }
  validates :implementacion_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  def implementacion_pagada_centavos = pagos_implementacion.sum(:monto_centavos)
  def saldo_implementacion_centavos = [ implementacion_centavos - implementacion_pagada_centavos, 0 ].max
end
