class ApplicationMailer < ActionMailer::Base
  # Remitente real (no el del generador): el correo de cambio de contraseña debe decir de quién viene y no caer en spam.
  # MAILER_FROM lo cambia por despliegue (p. ej. cuando se configure el dominio de correo en la Fase 2).
  default from: ENV.fetch("MAILER_FROM") { email_address_with_name("no-responder@corporativo504.com", Rails.configuration.x.app_name) }
  layout "mailer"
end
