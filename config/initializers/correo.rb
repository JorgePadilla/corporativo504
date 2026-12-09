# Correo (RUNBOOK.md, "Correo"). Los correos salen en segundo plano (deliver_later → Solid Queue). Una falla pasajera
# de red o de Resend se reintenta sola; un rechazo permanente (Net::SMTPFatalError, p. ej. correo inválido) queda
# como job fallido y sale en el resumen diario de la plataforma.
require "net/smtp"

Rails.application.config.after_initialize do
  ActionMailer::MailDeliveryJob.retry_on Net::OpenTimeout, Net::ReadTimeout, Net::SMTPServerBusy,
                                         Errno::ECONNREFUSED, Errno::ECONNRESET,
                                         wait: :polynomially_longer, attempts: 5
end
