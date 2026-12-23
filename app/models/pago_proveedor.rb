# Pago (abono) a un documento de proveedor (docs/DECISIONES.md, contabilidad fase 5). Se contabiliza al registrarlo
# (origen PagoProveedor, evento "registro"): Proveedores contra el medio:
#
#   caja        Caja de la tienda (con el turno si sale de una gaveta abierta: deja la salida, MovimientoCaja)
#   banco       la cuenta contable de la cuenta bancaria
#   caja_chica  Caja chica de la tienda (deja el gasto en la caja chica, MovimientoCajaChica, que el barrido no repite)
#
#   PagoProveedor.registrar!(documento:, monto: "500.00", medio: "banco", cuenta_bancaria:, fecha:, usuario:)
#   pago.anular!(motivo:, usuario:)   # solo por banco (el efectivo ya salió): partida espejo
class PagoProveedor < ApplicationRecord
  include MontosEnTexto

  MEDIOS = %w[caja banco caja_chica].freeze

  acts_as_tenant :empresa

  belongs_to :documento_proveedor
  belongs_to :cuenta_bancaria, optional: true
  belongs_to :tienda, optional: true
  belongs_to :sesion_caja, optional: true
  belongs_to :movimiento_caja, optional: true
  belongs_to :movimiento_caja_chica, optional: true
  belongs_to :usuario, optional: true

  enum :medio, MEDIOS.index_by(&:itself), prefix: :medio, validate: true
  montos_en_texto :monto

  normalizes :referencia, with: ->(texto) { texto.to_s.squish.presence }

  validates :fecha, presence: true
  validates :monto_centavos, numericality: { only_integer: true, greater_than: 0, message: "debe ser mayor que cero" }
  validates :referencia, length: { maximum: 80 }
  validate :reglas, on: :create

  scope :vigentes, -> { where(anulado_at: nil) }

  def self.registrar!(documento:, usuario:, **atributos)
    pago = new(documento_proveedor: documento, usuario: usuario, **atributos)
    pago.fecha = Reportes::Periodo.hoy if pago.sesion_caja_id || pago.medio_caja_chica?
    pago.fecha ||= Reportes::Periodo.hoy
    transaction do
      pago.validate!
      pago.salida_de_efectivo!
      pago.save!
      pago.contabilizar!
    end
    pago
  end

  def anulado? = anulado_at.present?
  def partida = Partida.find_by(origen: self, evento: "registro")

  def contabilizar!
    Contabilidad::Asiento.contabilizar!(fecha: fecha, concepto: concepto, tipo: "automatica", origen: self, evento: "registro",
                                        tienda: tienda, sesion_caja: sesion_caja, usuario: usuario, lineas: lineas)
  end

  def anular!(motivo:, usuario:)
    motivo = motivo.to_s.squish
    raise Contabilidad::Error, "Escriba el motivo de la anulación." if motivo.blank?

    reload
    raise Contabilidad::Error, "El pago ya está anulado." if anulado?
    raise Contabilidad::Error, "Solo se anula un pago por banco: el efectivo ya salió (registre una partida de ajuste)." unless medio_banco?

    transaction do
      update!(anulado_at: Time.current, motivo_anulacion: motivo.truncate(200))
      espejo = lineas.map { |l| l.merge(debe: l[:haber].to_i, haber: l[:debe].to_i) }
      Contabilidad::Asiento.contabilizar!(fecha: Reportes::Periodo.hoy, concepto: "Anulación: #{concepto} (#{motivo})".truncate(500),
                                          tipo: "automatica", origen: self, evento: "anulacion", tienda: tienda, usuario: usuario,
                                          lineas: espejo)
    end
  end

  # La salida del efectivo: de la gaveta del turno (MovimientoCaja) o de la caja chica (gasto en la caja chica).
  def salida_de_efectivo!
    motivo = "Pago a #{documento_proveedor.etiqueta}".truncate(200)
    if sesion_caja
      self.movimiento_caja = MovimientoCaja.registrar!(sesion_caja: sesion_caja, tipo: :salida, monto_centavos: monto_centavos,
                                                       motivo: motivo, usuario: usuario)
    elsif medio_caja_chica?
      caja = ::CajaChica.find_by(tienda_id: tienda_id)
      raise Contabilidad::Error, "La tienda no tiene caja chica." if caja.nil?

      operacion = ::CajaChica::Operacion.new(caja_chica: caja, usuario: usuario, tipo: "gasto", monto: Reportes::Formato.decimal(monto_centavos),
                                             categoria: "otro", descripcion: motivo)
      raise Contabilidad::Error, operacion.errors.full_messages.to_sentence unless operacion.guardar

      self.movimiento_caja_chica = operacion.movimiento
    end
  end

  def concepto = [ "Pago a #{documento_proveedor.etiqueta}", referencia ].compact.join(" · ").truncate(450)

  private
    def lineas
      contra = case medio
      when "banco" then cuenta_bancaria.cuenta_contable
      when "caja" then :caja
      else :caja_chica
      end
      [ { cuenta: :proveedores, debe: monto_centavos, proveedor: documento_proveedor.proveedor }, { cuenta: contra, haber: monto_centavos } ]
    end

    def reglas
      documento = documento_proveedor
      return if documento.nil?

      errors.add(:base, "El documento está anulado.") if documento.anulado?
      if monto_centavos.to_i > documento.saldo_centavos
        errors.add(:monto, "pasa del saldo del documento (#{Dinero.lempiras(documento.saldo_centavos)})")
      end
      desde = empresa&.contabilidad_desde
      errors.add(:fecha, "es anterior al inicio de la contabilidad") if fecha && desde && fecha < desde
      errors.add(:fecha, "no puede ser futura") if fecha && fecha > Reportes::Periodo.hoy
      errors.add(:fecha, "es anterior al documento") if fecha && !documento.de_apertura? && fecha < documento.fecha_documento
      case medio
      when "banco"
        errors.add(:cuenta_bancaria, "es obligatoria") if cuenta_bancaria.nil?
        errors.add(:cuenta_bancaria, "está desactivada") if cuenta_bancaria && !cuenta_bancaria.activa?
      when "caja", "caja_chica"
        errors.add(:tienda, "es obligatoria") if tienda.nil?
      end
      return if sesion_caja.nil?

      errors.add(:sesion_caja, "solo va en un pago por caja") unless medio_caja?
      errors.add(:sesion_caja, "es de otra tienda") if tienda && sesion_caja.caja.tienda_id != tienda_id
      errors.add(:sesion_caja, "ya está cerrada") unless SesionCaja.abierta.exists?(id: sesion_caja_id)
    end
end
