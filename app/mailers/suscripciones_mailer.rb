# Avisos de vencimiento a los admins de la empresa (frente correo-avisos). Los encola Plataforma::AvisosSuscripcion
# (AvisosSuscripcionJob, todos los días a las 7 a. m.). El texto distingue la prueba (nunca ha pagado: pagado_hasta
# vacío) de la suscripción pagada. No menciona bloqueo ni suspensión: todavía no existen (docs/CONTRATOS.md).
#
#   SuscripcionesMailer.por_vencer(suscripcion, usuario, 3).deliver_later   # 7, 3, 1 o 0 días
#   SuscripcionesMailer.vencida(suscripcion, usuario).deliver_later         # el primer día vencida
class SuscripcionesMailer < ApplicationMailer
  # El remitente es no-responder: el correo dice a dónde escribir para renovar. CONTACTO_SOPORTE lo cambia por despliegue.
  CONTACTO = ENV.fetch("CONTACTO_SOPORTE", "soporte@corporativo504.com")

  helper :dinero

  def por_vencer(suscripcion, usuario, dias)
    preparar(suscripcion, usuario)
    @dias = dias
    @cuando = case dias
    when 0 then "hoy"
    when 1 then "mañana"
    else "en #{dias} días"
    end
    verbo = @prueba ? "termina" : "vence"
    @aviso = "#{@que} #{verbo} el #{@fecha} (#{@cuando})"
    mail to: usuario.email, subject: "#{asunto} #{verbo} #{@cuando}"
  end

  def vencida(suscripcion, usuario)
    preparar(suscripcion, usuario)
    verbo = @prueba ? "terminó" : "venció"
    @aviso = "#{@que} #{verbo} el #{@fecha}"
    mail to: usuario.email, subject: "#{asunto} #{verbo} ayer"
  end

  private
    def preparar(suscripcion, usuario)
      @suscripcion = suscripcion
      @usuario = usuario
      @empresa = suscripcion.empresa
      @app = Rails.configuration.x.app_name
      @prueba = suscripcion.pagado_hasta.nil?
      @fecha = I18n.l(suscripcion.vence_el, format: :long)
      @que = @prueba ? "su periodo de prueba de #{@app}" : "su suscripción a #{@app}"
      @contacto = CONTACTO
    end

    def asunto = @prueba ? "Su periodo de prueba de #{@app}" : "Su suscripción a #{@app}"
end
