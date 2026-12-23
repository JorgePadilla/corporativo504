# Conciliación de una cuenta bancaria a una fecha de corte (docs/DECISIONES.md, contabilidad fase 4):
#
#   saldo del estado de cuenta = saldo en libros − movimientos en tránsito (registrados en libros, el banco aún no los refleja)
#
# Los movimientos bancarios que sí aparecen en el estado de cuenta se marcan (conciliacion_bancaria_id); los demás, hasta la
# fecha de corte y sin conciliar antes, quedan en tránsito. Solo se cierra si la diferencia es cero; cerrada no cambia.
#
#   conciliacion = ConciliacionBancaria.preparar(cuenta, fecha_corte:, saldo_estado_cuenta: "12,500.00",
#                                                 conciliados: [movimiento.id, ...], usuario:)
#   conciliacion.diferencia_centavos   # 0 = cuadra
#   conciliacion.cerrar!
class ConciliacionBancaria < ApplicationRecord
  include MontosEnTexto

  acts_as_tenant :empresa

  belongs_to :cuenta_bancaria
  belongs_to :usuario, optional: true
  has_many :movimientos, class_name: "MovimientoBancario", dependent: :nullify

  montos_en_texto :saldo_estado_cuenta

  validates :fecha_corte, presence: true
  validates_uniqueness_to_tenant :fecha_corte, scope: :cuenta_bancaria_id, message: "ya tiene una conciliación de esta cuenta"
  validates :notas, length: { maximum: 1_000 }
  validate :no_cambia_cerrada, on: :update

  scope :cerradas, -> { where.not(cerrada_at: nil) }
  scope :recientes, -> { order(fecha_corte: :desc, id: :desc) }

  # Crea o recalcula (si no está cerrada) la conciliación de la cuenta a la fecha: marca los conciliados y toma el saldo
  # en libros y lo que queda en tránsito.
  def self.preparar(cuenta, fecha_corte:, saldo_estado_cuenta:, conciliados: [], usuario: nil, notas: nil)
    conciliacion = find_or_initialize_by(cuenta_bancaria: cuenta, fecha_corte: fecha_corte)
    raise Contabilidad::Error, "La conciliación al #{I18n.l(fecha_corte)} ya está cerrada." if conciliacion.cerrada?

    conciliacion.assign_attributes(saldo_estado_cuenta: saldo_estado_cuenta.to_s, usuario: usuario, notas: notas)
    transaction do
      raise ActiveRecord::Rollback unless conciliacion.save

      ids = conciliacion.pendientes.where(id: Array(conciliados).map(&:to_i)).pluck(:id)
      conciliacion.movimientos.where.not(id: ids).update_all(conciliacion_bancaria_id: nil)
      MovimientoBancario.where(id: ids).update_all(conciliacion_bancaria_id: conciliacion.id)
      conciliacion.recalcular!
    end
    conciliacion
  end

  def cerrada? = cerrada_at.present?

  # Movimientos vigentes de la cuenta hasta el corte que no están en otra conciliación (los de esta incluidos).
  def pendientes
    MovimientoBancario.vigentes.where(cuenta_bancaria_id: cuenta_bancaria_id, fecha: ..fecha_corte)
                      .where("conciliacion_bancaria_id IS NULL OR conciliacion_bancaria_id = ?", id.to_i)
  end

  def en_transito = pendientes.where(conciliacion_bancaria_id: nil)

  def recalcular!
    transito = en_transito.to_a.sum(&:efecto_en_banco)
    update!(saldo_libros_centavos: cuenta_bancaria.saldo_libros(hasta: fecha_corte), en_transito_centavos: transito)
  end

  def saldo_conciliado_centavos = saldo_libros_centavos - en_transito_centavos
  def diferencia_centavos = saldo_estado_cuenta_centavos - saldo_conciliado_centavos
  def cuadra? = diferencia_centavos.zero?

  def cerrar!(usuario:)
    raise Contabilidad::Error, "La conciliación ya está cerrada." if cerrada?

    transaction do
      recalcular!
      raise Contabilidad::Error, "No cuadra: la diferencia es #{Dinero.lempiras(diferencia_centavos)}." unless cuadra?

      update!(cerrada_at: Time.current, usuario: usuario)
    end
  end

  private
    def no_cambia_cerrada
      errors.add(:base, "La conciliación está cerrada: no cambia.") if cerrada_at_was.present?
    end
end
