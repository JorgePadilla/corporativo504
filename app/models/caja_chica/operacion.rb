# Frente caja-chica. Registra un movimiento de la caja chica desde el formulario: gasto, reposición o ajuste.
#
#   operacion = CajaChica::Operacion.new(caja_chica:, usuario: Current.usuario,
#                                        tipo: "gasto", monto: "150.00", categoria: "combustible",
#                                        descripcion: "Gasolina de la moto", comprobante: archivo_subido)
#   operacion.guardar     # => true / false (motivos en operacion.errors)
#   operacion.movimiento  # => MovimientoCajaChica guardado
#
# Reposición desde la caja de ventas: tipo "reposicion", origen "caja" y sesion_caja: (un turno ABIERTO de la misma
# tienda; quien llama ya lo buscó con policy_scope(SesionCaja), así que otra empresa u otro turno que el usuario no
# puede operar ni llega aquí). En una sola transacción se registra la salida del turno (MovimientoCaja, motivo
# "Reposición caja chica") y la reposición con movimiento_caja_id: el efectivo esperado del arqueo baja lo mismo
# que sube la caja chica. Si algo falla no queda ninguna de las dos.
#
# Ajuste (admin): monto con signo (signo "suma" o "resta") y descripción obligatoria.
# Reglas que se leen de la base dentro de la transacción (SQLite la abre IMMEDIATE: dos gastos a la vez no pasan
# los dos con el mismo saldo): un gasto no pasa del saldo; un ajuste no deja el saldo negativo; la caja chica activa.
# El comprobante (solo en gastos) es opcional: JPG, PNG, WEBP o PDF de hasta 10 MB, con el tipo detectado por el
# contenido, como la foto de las compras (Compra::Registro).
class CajaChica::Operacion
  include ActiveModel::Model
  include ActiveModel::Attributes

  TIPOS = %w[gasto reposicion ajuste].freeze
  ORIGENES = %w[externo caja].freeze
  SIGNOS = %w[suma resta].freeze
  MOTIVO_REPOSICION = "Reposición caja chica"
  DESCRIPCION_MAXIMA = 200

  attribute :tipo, :string
  attribute :monto, :string
  attribute :categoria, :string
  attribute :descripcion, :string
  attribute :signo, :string
  attribute :origen, :string

  attr_reader :caja_chica, :usuario, :sesion_caja, :comprobante, :movimiento

  validates :tipo, inclusion: { in: TIPOS, message: "no es válido" }
  validates :categoria, inclusion: { in: MovimientoCajaChica::CATEGORIAS, message: "no es válida" }, if: :gasto?
  validates :signo, inclusion: { in: SIGNOS, message: "escoja si suma o resta" }, if: :ajuste?
  validates :origen, inclusion: { in: ORIGENES, message: "no es válido" }, if: :reposicion?
  validates :descripcion, length: { maximum: DESCRIPCION_MAXIMA }
  validate :descripcion_presente, :monto_valido, :turno_valido, :comprobante_valido

  def initialize(caja_chica:, usuario:, sesion_caja: nil, comprobante: nil, **atributos)
    @caja_chica = caja_chica
    @usuario = usuario
    @sesion_caja = sesion_caja
    @comprobante = comprobante.presence
    super(**atributos)
    self.origen = (sesion_caja ? "caja" : "externo") if origen.blank?
  end

  def gasto? = tipo == "gasto"
  def reposicion? = tipo == "reposicion"
  def ajuste? = tipo == "ajuste"
  def desde_caja? = reposicion? && origen == "caja"

  # Centavos del monto escrito (positivo); nil si está vacío o mal escrito.
  def monto_centavos
    return @monto_centavos if defined?(@monto_centavos)

    @monto_centavos = begin
      Cajas::Monto.parse(monto)
    rescue ArgumentError => error
      @error_monto = error.message
      nil
    end
  end

  # Lo que se guarda: el ajuste lleva el signo; gastos y reposiciones, positivos.
  def monto_guardado = ajuste? && signo == "resta" ? -monto_centavos : monto_centavos

  def guardar
    return false unless valid?

    ActiveRecord::Base.transaction do
      next unless reglas_de_saldo_cumplidas?

      movimiento_caja = registrar_salida_del_turno! if desde_caja?
      @movimiento = MovimientoCajaChica.new(caja_chica: caja_chica, usuario: usuario, tipo: tipo,
                                            categoria: (categoria if gasto?), monto_centavos: monto_guardado,
                                            descripcion: descripcion_final, movimiento_caja: movimiento_caja)
      adjuntar_comprobante if gasto? && comprobante
      @movimiento.save!
    end
    if errors.any?
      @movimiento = nil
      return false
    end
    true
  rescue ActiveRecord::RecordInvalid => error
    @movimiento = nil
    error.record.errors.full_messages.each { |mensaje| errors.add(:base, mensaje) }
    false
  rescue ActiveModel::RangeError
    @movimiento = nil
    errors.add(:base, "El monto es demasiado grande para guardarse")
    false
  end

  private
    def descripcion_limpia = descripcion.to_s.strip.presence

    # Gasto y ajuste piden descripción; la reposición tiene una por omisión.
    def descripcion_final
      return descripcion_limpia if descripcion_limpia
      return "Reposición desde #{sesion_caja.caja.nombre} (turno de #{sesion_caja.usuario.nombre})" if desde_caja?

      "Reposición"
    end

    def descripcion_presente
      errors.add(:descripcion, :blank) if (gasto? || ajuste?) && descripcion_limpia.nil?
    end

    def monto_valido
      if monto.to_s.strip.empty?
        errors.add(:monto, :blank)
      elsif monto_centavos.nil?
        errors.add(:base, @error_monto)
      elsif monto_centavos.zero?
        errors.add(:monto, "debe ser mayor que cero")
      end
    end

    def turno_valido
      return unless desde_caja?
      return errors.add(:base, "Escoja el turno de caja del que sale el efectivo.") if sesion_caja.nil?

      if sesion_caja.caja.tienda_id != caja_chica.tienda_id
        errors.add(:base, "El turno de #{sesion_caja.caja.nombre} es de otra tienda.")
      elsif !sesion_caja.abierta?
        errors.add(:base, "El turno de caja ya está cerrado.")
      end
    end

    def comprobante_valido
      return if comprobante.nil? || !gasto?

      unless comprobante.respond_to?(:read) && comprobante.respond_to?(:size) && comprobante.respond_to?(:original_filename)
        return errors.add(:comprobante, "no es un archivo")
      end

      if comprobante.size.to_i.zero?
        errors.add(:comprobante, "está vacío")
      elsif comprobante.size > ::Compra::Registro::FOTO_MAXIMO_BYTES
        errors.add(:comprobante, "pesa más de 10 MB")
      elsif (@tipo_comprobante = ::Compra::Registro.tipo_de_archivo(comprobante_io)).nil?
        errors.add(:comprobante, "debe ser una imagen JPG, PNG o WEBP, o un PDF (el archivo no es una imagen válida)")
      end
    end

    # Se relee la caja chica y su saldo dentro de la transacción.
    def reglas_de_saldo_cumplidas?
      caja = CajaChica.find(caja_chica.id)
      return falla("La caja chica de #{caja.tienda.nombre} está desactivada.") unless caja.activa?

      saldo = CajaChica::Saldos.saldo(caja)
      if gasto? && monto_centavos > saldo
        return falla("El gasto de #{Dinero.lempiras(monto_centavos)} es mayor que el saldo de la caja chica " \
                     "(#{Dinero.lempiras(saldo)}). Registre primero una reposición.")
      end
      if ajuste? && saldo + monto_guardado < 0
        return falla("El ajuste dejaría la caja chica con saldo negativo (el saldo es #{Dinero.lempiras(saldo)}).")
      end

      true
    end

    def falla(mensaje)
      errors.add(:base, mensaje)
      false
    end

    # MovimientoCaja::Registro (frente caja) vuelve a mirar en la base que el turno siga abierto y que la salida
    # no pase del efectivo esperado en la gaveta.
    def registrar_salida_del_turno!
      MovimientoCaja.registrar!(sesion_caja: sesion_caja, tipo: :salida, monto_centavos: monto_centavos,
                                motivo: MOTIVO_REPOSICION, usuario: usuario)
    end

    def adjuntar_comprobante
      @movimiento.comprobante.attach(io: comprobante_io, filename: nombre_comprobante, content_type: @tipo_comprobante,
                                     identify: false, metadata: { analyzed: true })
    end

    def comprobante_io = comprobante.respond_to?(:tempfile) ? comprobante.tempfile : comprobante

    def nombre_comprobante
      base = File.basename(comprobante.original_filename.to_s, ".*").gsub(/[^\p{L}\p{N}\-_ ]/, "").strip.first(80).presence
      extension = { "image/jpeg" => "jpg", "image/png" => "png", "image/webp" => "webp", "application/pdf" => "pdf" }
      "#{base || "comprobante"}.#{extension.fetch(@tipo_comprobante)}"
    end
end
