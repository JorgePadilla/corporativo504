# Vista previa en /rails/mailers (solo desarrollo): el resumen con los datos de la base de desarrollo y un correo fallido
# de ejemplo (en desarrollo Solid Queue no tiene tablas).
class PlataformaMailerPreview < ActionMailer::Preview
  def resumen_diario
    usuario = Usuario.find_by(plataforma: true) || Usuario.first
    resumen = Plataforma::ResumenDiario.new
    ejemplo = ActionMailer::MailDeliveryJob.new("PasswordsMailer", "reset", "deliver_now", args: [ usuario ]).serialize
    resumen.define_singleton_method(:ejecuciones_fallidas) { [ [ JSON.parse(ejemplo.to_json), 2.hours.ago ] ] }
    PlataformaMailer.resumen_diario(usuario, resumen)
  end
end
