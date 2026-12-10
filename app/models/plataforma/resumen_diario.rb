# Resumen diario de la plataforma (frente correo-avisos): lo manda ResumenPlataformaJob a las 7:15 a. m. a cada usuario
# plataforma activo, solo si hay algo que reportar.
#
#   resumen = Plataforma::ResumenDiario.new             # hoy: Date.current (fecha de Honduras)
#   resumen.requieren_atencion                          # { por_vencer: [Panel::Aviso], vencidas: [...], ... } sin grupos vacíos
#   resumen.avisos_sin_destinatario                     # [AvisosSuscripcion::Aviso] que hoy no salieron: sin admin a quién
#   resumen.cobrado_ayer                               # Panel::Cobro (suscripciones USD, implementaciones L)
#   resumen.pagos_suscripcion_ayer / pagos_implementacion_ayer
#   resumen.correos_fallidos                            # [CorreoFallido] de las últimas 24 horas
#   resumen.vacio?
#
# "Requieren atención" sale de Plataforma::Panel (mismas reglas que la consola). Las monedas no se mezclan.
# Los correos fallidos se leen de Solid Queue (otra base en producción; en desarrollo y pruebas no tiene tablas): si
# esa parte falla, se reporta el error y el resumen sale igual con lo demás.
class Plataforma::ResumenDiario
  GRUPOS = {
    por_vencer: "Por vencer", vencidas: "Vencidas", sin_suscripcion: "Sin suscripción",
    saldo_implementacion: "Implementación con saldo", sin_admin: "Sin admin activo"
  }.freeze
  CLASE_CORREO = "ActionMailer::MailDeliveryJob"

  # mailer y accion pueden venir vacíos (y destinatario también) si los argumentos no tienen el formato esperado.
  CorreoFallido = Data.define(:mailer, :accion, :destinatario, :fallo_at) do
    def nombre = mailer && accion ? "#{mailer}##{accion}" : nil
  end

  attr_reader :hoy, :ahora, :panel

  def initialize(hoy: Date.current, ahora: Time.current)
    @hoy = hoy
    @ahora = ahora
    @panel = Plataforma::Panel.new(hoy: hoy)
  end

  def ayer = hoy - 1

  def vacio?
    requieren_atencion.empty? && avisos_sin_destinatario.empty? && pagos_suscripcion_ayer.empty? &&
      pagos_implementacion_ayer.empty? && correos_fallidos.empty?
  end

  # Avisos de vencimiento que tocaban hoy y no salieron porque la empresa no tiene admin activo con contraseña creada
  # (p. ej. su único admin tiene la invitación pendiente: el panel sí lo cuenta como admin). Plataforma::AvisosSuscripcion
  # no guardó su clave, así que siguen pendientes a las 7:15.
  def avisos_sin_destinatario
    @avisos_sin_destinatario ||= Plataforma::AvisosSuscripcion.new(hoy: hoy).pendientes.select { |aviso| aviso.destinatarios.empty? }
  end

  def detalle_aviso(aviso)
    cuando = { 0 => "hoy", 1 => "mañana", -1 => "ayer" }.fetch(aviso.dias) { "en #{aviso.dias} días" }
    verbo = aviso.vencida? ? "venció" : "vence"
    "#{aviso.suscripcion.empresa.nombre_visible}: #{verbo} el #{I18n.l(aviso.suscripcion.vence_el, format: :long)} (#{cuando})"
  end

  # Los avisos del panel por grupo, en el orden de GRUPOS. El :vence del panel se parte en por vencer (0 a 7 días) y
  # vencidas.
  def requieren_atencion
    @requieren_atencion ||= panel.requieren_atencion.group_by { |aviso| grupo(aviso) }
                                 .sort_by { |grupo, _| GRUPOS.keys.index(grupo) }.to_h
  end

  # Una línea por aviso, igual en el correo HTML y en el de texto.
  def detalle(grupo, aviso)
    fila = aviso.fila
    nombre = fila.empresa.nombre_visible
    case grupo
    when :por_vencer
      dias = fila.suscripcion.dias_para_vencer(hoy: hoy)
      cuando = { 0 => "hoy", 1 => "mañana" }.fetch(dias) { "en #{dias} días" }
      "#{nombre}: #{fila.estado == :prueba ? "la prueba termina" : "vence"} el #{I18n.l(fila.vence_el, format: :long)} (#{cuando})"
    when :vencidas
      dias = -fila.suscripcion.dias_para_vencer(hoy: hoy)
      "#{nombre}: venció el #{I18n.l(fila.vence_el, format: :long)} (hace #{dias} #{dias == 1 ? "día" : "días"})"
    when :saldo_implementacion
      "#{nombre}: saldo de #{Dinero.lempiras(fila.saldo_implementacion_centavos)}"
    else
      nombre
    end
  end

  def pagos_suscripcion_ayer = @pagos_suscripcion_ayer ||= PagoSuscripcion.where(pagado_el: ayer).includes(:empresa).reorder(:id).to_a
  def pagos_implementacion_ayer = @pagos_implementacion_ayer ||= PagoImplementacion.where(pagado_el: ayer).includes(:empresa).reorder(:id).to_a

  def cobrado_ayer
    Plataforma::Panel::Cobro.new(suscripciones_centavos: pagos_suscripcion_ayer.sum(&:monto_centavos),
                                 implementaciones_centavos: pagos_implementacion_ayer.sum(&:monto_centavos))
  end

  def correos_fallidos
    @correos_fallidos ||= ejecuciones_fallidas.map { |argumentos, fallo_at| self.class.correo_fallido(argumentos, fallo_at) }
  rescue StandardError => error
    Rails.error.report(error, handled: true, context: { seccion: "resumen diario: correos fallidos" })
    @correos_fallidos = []
  end

  # [[argumentos serializados del job (Hash), cuándo falló]] de los MailDeliveryJob que fallaron en las últimas 24 horas.
  # Sin las tablas de Solid Queue (desarrollo y pruebas) no hay nada que leer. Las pruebas reemplazan este método.
  def ejecuciones_fallidas
    return [] unless SolidQueue::FailedExecution.table_exists?

    SolidQueue::FailedExecution.joins(:job).where(solid_queue_jobs: { class_name: CLASE_CORREO })
                               .where(created_at: (ahora - 24.hours)..ahora).includes(:job).order(:created_at)
                               .map { |fallida| [ fallida.job.arguments, fallida.created_at ] }
  end

  # Lee mailer, acción y destinatario de los argumentos de un MailDeliveryJob ya serializados (JSON):
  #   { "arguments" => [ "PasswordsMailer", "reset", "deliver_now", { "args" => [ { "_aj_globalid" => "gid://…/Usuario/3" } ] } ] }
  # El destinatario es el correo del primer Usuario de los argumentos (o el primer texto con forma de correo). Lo que no
  # tenga ese formato queda vacío: nunca revienta.
  def self.correo_fallido(argumentos, fallo_at)
    lista = argumentos["arguments"] if argumentos.is_a?(Hash)
    lista = [] unless lista.is_a?(Array)
    mailer, accion = lista.first(2)
    mailer = accion = nil unless mailer.is_a?(String) && accion.is_a?(String)
    CorreoFallido.new(mailer: mailer, accion: accion, destinatario: destinatario(lista.drop(2)), fallo_at: fallo_at)
  rescue StandardError
    CorreoFallido.new(mailer: nil, accion: nil, destinatario: nil, fallo_at: fallo_at)
  end

  def self.destinatario(valor)
    textos = []
    gids = []
    recorrer(valor) { |clave, texto| clave == "_aj_globalid" ? gids << texto : textos << texto }
    usuario_id = gids.filter_map { |gid| GlobalID.parse(gid) }.find { |gid| gid.model_name == "Usuario" }&.model_id
    (usuario_id && Usuario.find_by(id: usuario_id)&.email) || textos.find { |texto| texto.match?(URI::MailTo::EMAIL_REGEXP) }
  end

  # Cada texto dentro de arreglos y hashes anidados, con la clave del hash donde está (nil en un arreglo).
  def self.recorrer(valor, clave = nil, &bloque)
    case valor
    when Hash then valor.each { |k, v| recorrer(v, k, &bloque) }
    when Array then valor.each { |v| recorrer(v, nil, &bloque) }
    when String then bloque.call(clave, valor)
    end
  end
  private_class_method :recorrer

  private
    def grupo(aviso)
      return aviso.tipo unless aviso.tipo == :vence

      aviso.fila.suscripcion.dias_para_vencer(hoy: hoy).negative? ? :vencidas : :por_vencer
    end
end
