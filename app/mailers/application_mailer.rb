class ApplicationMailer < ActionMailer::Base
  # Remitente real (no el del generador): el correo debe decir de quién viene y no caer en spam. Resend solo acepta
  # remitentes del dominio verificado (corporativo504.com, RUNBOOK.md "Correo"). MAILER_FROM lo cambia por despliegue.
  default from: ENV.fetch("MAILER_FROM") { email_address_with_name("no-responder@corporativo504.com", Rails.configuration.x.app_name) }
  layout "mailer"
  helper :correo
end
