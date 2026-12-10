# Correos para los usuarios plataforma (frente correo-avisos).
#
#   PlataformaMailer.resumen_diario(usuario, Date.current).deliver_later   # ResumenPlataformaJob: arma el resumen al enviar
#   PlataformaMailer.resumen_diario(usuario, resumen)                       # pruebas y vista previa: un resumen ya armado
class PlataformaMailer < ApplicationMailer
  helper :dinero

  def resumen_diario(usuario, resumen_o_fecha)
    @usuario = usuario
    @resumen = resumen_o_fecha.is_a?(Date) ? Plataforma::ResumenDiario.new(hoy: resumen_o_fecha) : resumen_o_fecha
    return if @resumen.vacio? # p. ej. un reintento horas después, cuando ya no queda nada que reportar
    mail to: usuario.email, subject: "Resumen diario de #{Rails.configuration.x.app_name}: #{I18n.l(@resumen.hoy, format: :long)}"
  end
end
