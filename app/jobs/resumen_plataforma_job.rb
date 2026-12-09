# Resumen diario de la plataforma para cada usuario plataforma activo: lo que requiere atención, lo cobrado ayer y los
# correos que no salieron. Solo se manda si hay algo que reportar. Programado en config/recurring.yml:
# every day at 7:15am America/Tegucigalpa.
#
# deliver_later con la fecha (no el resumen, que Active Job no serializa): el mailer vuelve a armar el resumen, y cada
# correo tiene los reintentos de MailDeliveryJob (config/initializers/correo.rb) ante una falla pasajera de Resend.
class ResumenPlataformaJob < ApplicationJob
  queue_as :default

  def perform(hoy: Date.current)
    resumen = Plataforma::ResumenDiario.new(hoy: hoy)
    return if resumen.vacio?

    Usuario.activos.where(plataforma: true).order(:id).each do |usuario|
      PlataformaMailer.resumen_diario(usuario, hoy).deliver_later
    end
  end
end
