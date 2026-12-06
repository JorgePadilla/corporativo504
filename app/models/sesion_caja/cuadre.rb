# Frente dueño: caja (docs/CONTRATOS.md). Apertura, cuadre y cierre del turno, y aprobación de diferencias.
#
#   sesion = SesionCaja.abrir!(caja:, usuario:, fondo_inicial_centavos: 100_000)
#   sesion.efectivo_esperado_actual_centavos   # v_cierre_sesion.efectivo_esperado_calculado_centavos (en vivo)
#   sesion.cerrar!(efectivo_contado_centavos: 85_900, notas: "Retiro entregado a gerencia")
#   sesion.diferencia_centavos                 # contado − esperado (guardado al cerrar); < 0 faltante, > 0 sobrante
#   sesion.aprobar_diferencia!(supervisor: usuario)
#
# Al cerrar se guardan, en la misma transacción, el esperado calculado de ese momento, el contado y la diferencia.
# Los reportes usan lo guardado: lo que pase después (p. ej. una anulación) no cambia el cuadre del turno.
# Una diferencia (faltante o sobrante) queda pendiente hasta que un supervisor la aprueba (sesiones_caja.supervisor_id).
module SesionCaja::Cuadre
  extend ActiveSupport::Concern

  # Error de negocio con mensaje para mostrar al usuario.
  class Error < StandardError; end

  NOTAS_MAXIMO = 500

  included do
    validates :fondo_inicial_centavos, numericality: { less_than_or_equal_to: Cajas::Monto::MAXIMO_CENTAVOS }

    scope :con_diferencia, -> { cerradas.where.not(diferencia_centavos: 0) }
    scope :por_aprobar, -> { con_diferencia.where(supervisor_id: nil) }
  end

  class_methods do
    # Notas del cierre sin espacios a los lados y con saltos de línea \n (el navegador manda \r\n).
    def normalizar_notas(notas) = notas.to_s.gsub("\r\n", "\n").strip.presence

    # Abre un turno en la caja. Una sola sesión abierta por caja (índice parcial una_sesion_abierta).
    def abrir!(caja:, usuario:, fondo_inicial_centavos:)
      raise Error, "La caja #{caja.nombre} está desactivada." unless caja.activa?
      raise Error, "La tienda #{caja.tienda.nombre} está desactivada." unless caja.tienda.activa?
      raise Error, "El fondo inicial debe ser un monto en centavos." unless fondo_inicial_centavos.is_a?(Integer)
      raise Error, "El fondo inicial no puede ser negativo." if fondo_inicial_centavos.negative?
      raise Error, Cajas::Monto.mensaje_maximo if fondo_inicial_centavos > Cajas::Monto::MAXIMO_CENTAVOS
      raise Error, "La caja #{caja.nombre} ya tiene un turno abierto." if caja.sesion_abierta

      create!(caja: caja, usuario: usuario, fondo_inicial_centavos: fondo_inicial_centavos, abierta_at: Time.current)
    rescue ActiveRecord::RecordNotUnique
      raise Error, "La caja #{caja.nombre} ya tiene un turno abierto."
    rescue ActiveRecord::RecordInvalid => error
      raise Error, error.record.errors.full_messages.to_sentence
    end
  end

  def cerrada? = !abierta?

  # Fila de v_cierre_sesion recién leída (sumas por forma de pago, devoluciones, movimientos y esperado).
  def cuadre = CierreSesion.find(id)

  # Lo que debería haber en la gaveta ahora: fondo + efectivo − devoluciones en efectivo + entradas − salidas.
  def efectivo_esperado_actual_centavos
    CierreSesion.where(sesion_id: id).pick(:efectivo_esperado_calculado_centavos)
  end

  # Esperado que vale para mostrar: el calculado mientras está abierta, el guardado después del cierre.
  def efectivo_esperado_vigente_centavos
    abierta? ? efectivo_esperado_actual_centavos : efectivo_esperado_centavos
  end

  def entradas_centavos = movimientos_caja.tipo_entrada.sum(:monto_centavos)
  def salidas_centavos = movimientos_caja.tipo_salida.sum(:monto_centavos)

  # Cierra el turno: guarda esperado (calculado en SQL en este momento), contado y diferencia en una transacción.
  # La condición cerrada_at IS NULL en el UPDATE impide cerrar dos veces (dos pestañas, doble clic).
  def cerrar!(efectivo_contado_centavos:, notas: nil)
    contado = efectivo_contado_centavos
    raise Error, "El efectivo contado debe ser un monto en centavos." unless contado.is_a?(Integer)
    raise Error, "El efectivo contado no puede ser negativo." if contado.negative?
    notas = self.class.normalizar_notas(notas)
    raise Error, "Las notas del cierre no pueden pasar de #{NOTAS_MAXIMO} caracteres." if notas.to_s.length > NOTAS_MAXIMO

    self.class.transaction do
      esperado = efectivo_esperado_actual_centavos
      # Con montos dentro de Cajas::Monto::MAXIMO_CENTAVOS no pasa; si la suma desbordara, SQLite daría un Float.
      raise Error, "El efectivo esperado del turno no se pudo calcular." unless esperado.is_a?(Integer)

      ahora = Time.current
      filas = self.class.where(id: id, cerrada_at: nil).update_all(
        cerrada_at: ahora, efectivo_esperado_centavos: esperado, efectivo_contado_centavos: contado,
        diferencia_centavos: contado - esperado, notas: notas, updated_at: ahora
      )
      raise Error, "El turno ya estaba cerrado." unless filas == 1
    end
    reload
  end

  def diferencia? = cerrada? && diferencia_centavos.to_i != 0
  def faltante? = cerrada? && diferencia_centavos.to_i.negative?
  def sobrante? = cerrada? && diferencia_centavos.to_i.positive?
  def cuadrada? = cerrada? && diferencia_centavos.to_i.zero?
  def aprobacion_pendiente? = diferencia? && supervisor_id.nil?
  def aprobada? = diferencia? && supervisor_id.present?

  # "Caja cuadrada", "Faltante" o "Sobrante" (nil mientras está abierta).
  def resultado_cierre
    if cuadrada? then "Caja cuadrada"
    elsif faltante? then "Faltante"
    elsif sobrante? then "Sobrante"
    end
  end

  # El supervisor acepta la diferencia del cierre (queda su usuario en sesiones_caja.supervisor_id).
  def aprobar_diferencia!(supervisor:)
    raise Error, "Este turno no tiene una diferencia pendiente de aprobar." unless aprobacion_pendiente?
    raise Error, "La diferencia de su propio turno la aprueba otro supervisor." if supervisor.id == usuario_id

    aprobadas = self.class.where(id: id, supervisor_id: nil).update_all(supervisor_id: supervisor.id, updated_at: Time.current)
    raise Error, "La diferencia ya fue aprobada." unless aprobadas == 1

    reload
  end
end
