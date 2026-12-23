# Partida (asiento) del Libro Diario: fecha, concepto y líneas que cuadran (debe = haber). Nace en borrador y se
# contabiliza una vez (Partida#contabilizar!); contabilizada no cambia ni se borra: se corrige con una partida de
# reversión (Contabilidad::Reversion), como pide el Código de Comercio (Art. 434). La base lo garantiza con triggers.
#
#   tipo     automatica (del POS, con origen + evento) manual apertura ajuste cierre reversion
#   numero   correlativo por empresa y ejercicio, sin huecos: se asigna al cerrar el mes (antes: "Provisional")
class Partida < ApplicationRecord
  include Partida::Contabilizacion

  TIPOS = %w[automatica manual apertura ajuste cierre reversion].freeze

  acts_as_tenant :empresa

  has_many :lineas, -> { order(:id) }, class_name: "PartidaLinea", inverse_of: :partida, dependent: :delete_all
  belongs_to :origen, polymorphic: true, optional: true
  belongs_to :tienda, optional: true
  belongs_to :sesion_caja, optional: true
  belongs_to :usuario, optional: true
  belongs_to :revierte_partida, class_name: "Partida", optional: true
  has_one :reversion, class_name: "Partida", foreign_key: :revierte_partida_id, inverse_of: :revierte_partida,
                      dependent: :restrict_with_error

  accepts_nested_attributes_for :lineas, allow_destroy: true, reject_if: :linea_vacia?

  enum :tipo, TIPOS.index_by(&:itself), prefix: :tipo, validate: true
  enum :estado, { borrador: "borrador", contabilizada: "contabilizada" }, prefix: :estado, validate: true

  normalizes :concepto, with: ->(concepto) { concepto.to_s.squish }

  validates :fecha, presence: true
  validates :concepto, presence: true, length: { maximum: 500 }
  validate :fecha_dentro_de_la_contabilidad
  validate :solo_borrador_se_edita, on: :update

  before_validation { self.ejercicio = fecha.year if fecha }

  scope :contabilizadas, -> { where(estado: "contabilizada") }
  scope :en_orden, -> { order(:fecha, :numero, :contabilizada_at, :id) }
  scope :entre, ->(desde, hasta) { where(fecha: desde..hasta) }

  def total_debe = lineas.sum(&:debe_centavos)
  def total_haber = lineas.sum(&:haber_centavos)
  def cuadra? = total_debe == total_haber && total_debe.positive?
  def numero_visible = numero ? format("%05d", numero) : "Provisional ##{id}"
  def extemporanea? = fecha_origen.present?
  def revertida? = reversion.present?
  def revertible? = estado_contabilizada? && !tipo_reversion? && !revertida?

  def destroy
    raise ActiveRecord::ReadOnlyRecord, "Una partida contabilizada no se borra" if estado_contabilizada?

    super
  end

  private
    def linea_vacia?(atributos)
      atributos["id"].blank? && atributos["cuenta_contable_id"].blank? &&
        atributos.values_at("debe", "haber", "debe_centavos", "haber_centavos").all? { |valor| valor.to_s.strip.in?([ "", "0" ]) }
    end

    def fecha_dentro_de_la_contabilidad
      desde = empresa&.contabilidad_desde
      return if fecha.nil? || desde.nil? || fecha >= desde

      errors.add(:fecha, "es anterior al inicio de la contabilidad (#{I18n.l(desde)})")
    end

    def solo_borrador_se_edita
      return unless estado_was == "contabilizada" && changed?
      return if changed == [ "numero" ] && numero_was.nil?

      errors.add(:base, "La partida está contabilizada: no se modifica (corrija con una partida de reversión).")
    end
end
