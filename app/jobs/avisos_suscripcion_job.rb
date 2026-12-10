# Avisos de vencimiento de la suscripción a los admins de cada empresa (7, 3, 1 y 0 días antes y el primer día vencida).
# Programado en config/recurring.yml: every day at 7am America/Tegucigalpa. La lógica está en
# Plataforma::AvisosSuscripcion; correrlo dos veces el mismo día no repite correos.
class AvisosSuscripcionJob < ApplicationJob
  queue_as :default

  def perform(hoy: Date.current)
    Plataforma::AvisosSuscripcion.new(hoy: hoy).enviar!
  end
end
