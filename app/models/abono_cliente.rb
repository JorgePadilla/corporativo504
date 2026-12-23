# Abono (cobro) de una cuenta por cobrar (docs/DECISIONES.md, contabilidad fase 6). Se contabiliza al registrarlo (origen
# AbonoCliente, evento "registro"): el medio contra Clientes.
#
#   caja   Caja de la tienda (con el turno si entra a una gaveta abierta: deja la entrada, MovimientoCaja)
#   banco  la cuenta contable de la cuenta bancaria
#
#   AbonoCliente.registrar!(cuenta_por_cobrar:, monto: "500.00", medio: "caja", tienda:, sesion_caja:, usuario:)
#   abono.anular!(motivo:, usuario:)   # solo por banco: partida espejo
class AbonoCliente < ApplicationRecord
  include MontosEnTexto

  MEDIOS = %w[caja banco].freeze

  acts_as_tenant :empresa

  belongs_to :cuenta_por_cobrar
  belongs_to :cuenta_bancaria, optional: true
  belongs_to :tienda, optional: true
  belongs_to :sesion_caja, optional: true
  belongs_to :movimiento_caja, optional: true
  belongs_to :usuario, optional: true

  enum :medio, MEDIOS.index_by(&:itself), prefix: :medio, validate: true
  montos_en_texto :monto

  normalizes :referencia, with: ->(texto) { texto.to_s.squish.presence }

  validates :fecha, presence: true
  validates :monto_centavos, numericality: { only_integer: true, greater_than: 0, message: "debe ser mayor que cero" }
  validates :referencia, length: { maximum: 80 }
  validate :reglas, on: :create

  scope :vigentes, -> { where(anulado_at: nil) }

  def self.registrar!(cuenta_por_cobrar:, usuario:, **atributos)
    abono = new(cuenta_por_cobrar: cuenta_por_cobrar, usuario: usuario, **atributos)
    abono.fecha = Reportes::Periodo.hoy if abono.sesion_caja_id || abono.fecha.nil?
    transaction do
      abono.validate!
      abono.entrada_a_la_gaveta! if abono.sesion_caja
      abono.save!
      abono.contabilizar!
    end
    abono
  end

  def anulado? = anulado_at.present?
  def partida = Partida.find_by(origen: self, evento: "registro")

  def contabilizar!
    Contabilidad::Asiento.contabilizar!(fecha: fecha, concepto: concepto, tipo: "automatica", origen: self, evento: "registro",
                                        tienda: tienda || cuenta_por_cobrar.tienda, sesion_caja: sesion_caja, usuario: usuario, lineas: lineas)
  end

  def anular!(motivo:, usuario:)
    motivo = motivo.to_s.squish
    raise Contabilidad::Error, "Escriba el motivo de la anulación." if motivo.blank?

    reload
    raise Contabilidad::Error, "El abono ya está anulado." if anulado?
    raise Contabilidad::Error, "Solo se anula un abono por banco: el efectivo ya entró (registre una partida de ajuste)." unless medio_banco?

    transaction do
      update!(anulado_at: Time.current, motivo_anulacion: motivo.truncate(200))
      espejo = lineas.map { |l| l.merge(debe: l[:haber].to_i, haber: l[:debe].to_i) }
      Contabilidad::Asiento.contabilizar!(fecha: Reportes::Periodo.hoy, concepto: "Anulación: #{concepto} (#{motivo})".truncate(500),
                                          tipo: "automatica", origen: self, evento: "anulacion", tienda: tienda || cuenta_por_cobrar.tienda,
                                          usuario: usuario, lineas: espejo)
    end
  end

  def entrada_a_la_gaveta!
    self.movimiento_caja = MovimientoCaja.registrar!(sesion_caja: sesion_caja, tipo: :entrada, monto_centavos: monto_centavos,
                                                     motivo: "Abono de #{cuenta_por_cobrar.cliente_nombre} (#{cuenta_por_cobrar.referencia})".truncate(200),
                                                     usuario: usuario)
  end

  def concepto = [ "Abono de #{cuenta_por_cobrar.cliente_nombre}", cuenta_por_cobrar.referencia, referencia ].compact.join(" · ").truncate(450)

  private
    def lineas
      medio_cuenta = medio_banco? ? cuenta_bancaria.cuenta_contable : :caja
      [ { cuenta: medio_cuenta, debe: monto_centavos }, { cuenta: :clientes, haber: monto_centavos, cliente: cuenta_por_cobrar.cliente } ]
    end

    def reglas
      cuenta = cuenta_por_cobrar
      return if cuenta.nil?

      errors.add(:base, "La cuenta por cobrar está anulada.") if cuenta.anulada?
      errors.add(:monto, "pasa del saldo (#{Dinero.lempiras([ cuenta.saldo_centavos, 0 ].max)})") if monto_centavos.to_i > cuenta.saldo_centavos
      desde = empresa&.contabilidad_desde
      errors.add(:fecha, "es anterior al inicio de la contabilidad") if fecha && desde && fecha < desde
      errors.add(:fecha, "no puede ser futura") if fecha && fecha > Reportes::Periodo.hoy
      if medio_banco?
        errors.add(:cuenta_bancaria, "es obligatoria") if cuenta_bancaria.nil?
      elsif tienda.nil?
        errors.add(:tienda, "es obligatoria")
      end
      return if sesion_caja.nil?

      errors.add(:sesion_caja, "solo va en un abono por caja") unless medio_caja?
      errors.add(:sesion_caja, "es de otra tienda") if tienda && sesion_caja.caja.tienda_id != tienda_id
      errors.add(:sesion_caja, "ya está cerrada") unless SesionCaja.abierta.exists?(id: sesion_caja_id)
    end
end
