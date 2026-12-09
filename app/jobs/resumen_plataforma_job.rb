# Resumen diario de la plataforma para cada usuario plataforma activo: lo que requiere atención, lo cobrado ayer y los
# correos que no salieron. Solo se manda si hay algo que reportar. Programado en config/recurring.yml:
# every day at 7:15am America/Tegucigalpa.
#
# deliver_now (no deliver_later): el resumen es un objeto en memoria que Active Job no serializa, y este job ya corre en
# segundo plano. Si el envío falla, el job queda fallido en Solid Queue.
class ResumenPlataformaJob < ApplicationJob
  queue_as :default

  def perform(hoy: Date.current)
    resumen = Plataforma::ResumenDiario.new(hoy: hoy)
    return if resumen.vacio?

    Usuario.activos.where(plataforma: true).order(:id).each do |usuario|
      PlataformaMailer.resumen_diario(usuario, resumen).deliver_now
    end
  end
end
