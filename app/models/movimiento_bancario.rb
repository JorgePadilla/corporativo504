# Lo que entra o sale de una cuenta bancaria sin pasar por el POS (docs/DECISIONES.md, contabilidad fase 4). Cada uno
# se contabiliza en la misma transacción en que se registra (origen MovimientoBancario, evento "registro"):
#
#   deposito_caja           Banco          contra Caja (de la tienda; con el turno si sale de una gaveta abierta)
#   liquidacion_tarjetas    Banco (neto) + Comisiones de tarjeta   contra Tarjetas por liquidar (neto + comisión)
#   transferencia_recibida  Banco          contra la contrapartida que se escoja (p. ej. un préstamo, otros ingresos)
#   abono                   Banco          contra la contrapartida (intereses ganados, nota de crédito del banco...)
#   cargo                   la contrapartida (comisión, intereses...) contra Banco
#   retiro                  la contrapartida (p. ej. Caja general) contra Banco
#
#   MovimientoBancario.registrar!(cuenta_bancaria:, tipo: "deposito_caja", monto: "5,000.00", tienda:, sesion_caja:,
#                                 descripcion: "Depósito del cierre", usuario: Current.usuario)
#   movimiento.anular!(motivo: "Duplicado", usuario:)   # partida espejo (evento "anulacion"); no se borra
#
# El depósito desde un turno abierto deja además la salida de la gaveta (MovimientoCaja), que el barrido ya no
# contabiliza aparte (Fuentes::MovimientoDeCaja la excluye).
class MovimientoBancario < ApplicationRecord
  include MontosEnTexto

  TIPOS = %w[deposito_caja liquidacion_tarjetas transferencia_recibida abono cargo retiro].freeze
  ENTRADAS = %w[deposito_caja liquidacion_tarjetas transferencia_recibida abono].freeze
  CON_CONTRAPARTIDA = %w[transferencia_recibida abono cargo retiro].freeze

  acts_as_tenant :empresa

  belongs_to :cuenta_bancaria
  belongs_to :cuenta_contrapartida, class_name: "CuentaContable", optional: true
  belongs_to :tienda, optional: true
  belongs_to :sesion_caja, optional: true
  belongs_to :movimiento_caja, optional: true
  belongs_to :conciliacion_bancaria, optional: true
  belongs_to :usuario, optional: true

  enum :tipo, TIPOS.index_by(&:itself), prefix: :tipo, validate: true
  montos_en_texto :monto, :comision

  normalizes :descripcion, :referencia, with: ->(texto) { texto.to_s.squish.presence }

  validates :fecha, presence: true
  validates :monto_centavos, numericality: { only_integer: true, greater_than: 0, message: "debe ser mayor que cero" }
  validates :comision_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :descripcion, presence: true, length: { maximum: 300 }
  validates :referencia, length: { maximum: 80 }
  validate :fecha_contable, :reglas_del_tipo, on: :create

  scope :vigentes, -> { where(anulado_at: nil) }
  scope :recientes, -> { order(fecha: :desc, id: :desc) }

  def self.registrar!(usuario:, **atributos)
    movimiento = new(usuario: usuario, **atributos)
    movimiento.fecha = Reportes::Periodo.hoy if movimiento.sesion_caja_id
    transaction do
      movimiento.validate!
      movimiento.salida_de_la_gaveta! if movimiento.sesion_caja
      movimiento.save!
      movimiento.contabilizar!
    end
    movimiento
  end

  def entrada? = ENTRADAS.include?(tipo)
  def anulado? = anulado_at.present?

  # Monto con signo en el banco: + entra, − sale.
  def efecto_en_banco = entrada? ? monto_centavos : -monto_centavos

  def partida = Partida.find_by(origen: self, evento: "registro")
  def partida_de_anulacion = Partida.find_by(origen: self, evento: "anulacion")

  def contabilizar!
    Contabilidad::Asiento.contabilizar!(fecha: fecha, concepto: concepto, tipo: "automatica", origen: self, evento: "registro",
                                        tienda: tienda, sesion_caja: sesion_caja, usuario: usuario, lineas: lineas)
  end

  def anular!(motivo:, usuario:)
    motivo = motivo.to_s.squish
    raise Contabilidad::Error, "Escriba el motivo de la anulación." if motivo.blank?

    reload
    raise Contabilidad::Error, "El movimiento ya está anulado." if anulado?
    raise Contabilidad::Error, "El movimiento está en una conciliación cerrada." if conciliacion_bancaria&.cerrada?

    transaction do
      update!(anulado_at: Time.current, motivo_anulacion: motivo.truncate(200), conciliacion_bancaria: nil)
      # La gaveta no recupera el efectivo: vuelve a Caja de la tienda sin turno (el cuadre del turno no cambia).
      espejo = lineas.map { |l| l.merge(debe: l[:haber].to_i, haber: l[:debe].to_i).except(:sesion_caja) }
      Contabilidad::Asiento.contabilizar!(fecha: Reportes::Periodo.hoy, concepto: "Anulación: #{concepto} (#{motivo})".truncate(500),
                                          tipo: "automatica", origen: self, evento: "anulacion", tienda: tienda,
                                          usuario: usuario, lineas: espejo)
    end
  end

  def salida_de_la_gaveta!
    self.movimiento_caja = MovimientoCaja.registrar!(sesion_caja: sesion_caja, tipo: :salida, monto_centavos: monto_centavos,
                                                     motivo: "Depósito al banco #{cuenta_bancaria.etiqueta}".truncate(200),
                                                     usuario: usuario)
  end

  def concepto
    texto = I18n.t("contabilidad.tipos_movimiento_bancario.#{tipo}")
    [ "#{texto} · #{cuenta_bancaria.etiqueta}", descripcion, referencia ].compact.join(" · ").truncate(450)
  end

  private
    def banco = cuenta_bancaria.cuenta_contable

    def lineas
      case tipo
      when "deposito_caja"
        [ { cuenta: banco, debe: monto_centavos }, { cuenta: :caja, haber: monto_centavos } ]
      when "liquidacion_tarjetas"
        [ { cuenta: banco, debe: monto_centavos }, { cuenta: :comisiones_tarjeta, debe: comision_centavos },
          { cuenta: :tarjetas_por_liquidar, haber: monto_centavos + comision_centavos } ]
      when "transferencia_recibida", "abono"
        [ { cuenta: banco, debe: monto_centavos }, { cuenta: cuenta_contrapartida, haber: monto_centavos } ]
      else
        [ { cuenta: cuenta_contrapartida, debe: monto_centavos }, { cuenta: banco, haber: monto_centavos } ]
      end
    end

    def fecha_contable
      return if fecha.nil?

      desde = empresa&.contabilidad_desde
      errors.add(:fecha, "es anterior al inicio de la contabilidad (#{I18n.l(desde)})") if desde && fecha < desde
      errors.add(:fecha, "no puede ser futura") if fecha > Reportes::Periodo.hoy
    end

    def reglas_del_tipo
      errors.add(:cuenta_bancaria, "está desactivada") if cuenta_bancaria && !cuenta_bancaria.activa?
      errors.add(:comision, "solo va en la liquidación de tarjetas") if comision_centavos.to_i.positive? && !tipo_liquidacion_tarjetas?
      if CON_CONTRAPARTIDA.include?(tipo)
        if cuenta_contrapartida.nil?
          errors.add(:cuenta_contrapartida, "es obligatoria")
        elsif !cuenta_contrapartida.acepta_movimiento? || !cuenta_contrapartida.activa?
          errors.add(:cuenta_contrapartida, "debe ser una cuenta de movimiento activa")
        elsif cuenta_contrapartida_id == cuenta_bancaria&.cuenta_contable_id
          errors.add(:cuenta_contrapartida, "no puede ser la misma cuenta del banco")
        end
      end
      reglas_del_deposito if tipo_deposito_caja?
      errors.add(:sesion_caja, "solo va en un depósito de caja") if sesion_caja_id && !tipo_deposito_caja?
    end

    def reglas_del_deposito
      return errors.add(:tienda, "es obligatoria") if tienda.nil?
      return if sesion_caja.nil?

      errors.add(:sesion_caja, "es de otra tienda") if sesion_caja.caja.tienda_id != tienda_id
      errors.add(:sesion_caja, "ya está cerrada") unless SesionCaja.abierta.exists?(id: sesion_caja_id)
    end
end
