# Correos para los usuarios plataforma (frente correo-avisos).
#
#   PlataformaMailer.resumen_diario(usuario, Plataforma::ResumenDiario.new).deliver_now   # ResumenPlataformaJob
class PlataformaMailer < ApplicationMailer
  helper :dinero

  def resumen_diario(usuario, resumen)
    @usuario = usuario
    @resumen = resumen
    mail to: usuario.email, subject: "Resumen diario de #{Rails.configuration.x.app_name}: #{I18n.l(resumen.hoy, format: :long)}"
  end
end
