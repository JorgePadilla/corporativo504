# Autorización del SAR para una caja y un tipo de documento (Art. 59).
class CaiRango < ApplicationRecord
  include CaiRango::Administracion

  self.table_name = "cai_rangos"

  acts_as_tenant :empresa

  belongs_to :caja
  has_many :facturas, dependent: :restrict_with_error

  # Clave legible => código del SAR (Acuerdo 609-2017).
  TIPOS_DOCUMENTO = { factura: "01", nota_credito: "06", nota_debito: "07" }.freeze
  enum :tipo_documento, TIPOS_DOCUMENTO, validate: true

  # Aviso anticipado (docs/PLAN.md, alertas de negocio).
  DIAS_AVISO = 30
  DISPONIBLES_AVISO = 500

  validates :cai, presence: true
  valida_booleano :activo
  validates :rango_inicial, :rango_final, numericality: { only_integer: true, greater_than: 0 }
  validates :rango_final, comparison: { greater_than_or_equal_to: :rango_inicial }, if: -> { rango_inicial && rango_final }
  validates :fecha_limite, presence: true

  scope :activos, -> { where(activo: true) }
  # Activos y no vencidos en la fecha de Honduras. (Agotado o no depende de la serie.)
  scope :vigentes, ->(en: Date.current) { activos.where(fecha_limite: en..) }

  def vencido?(en: Date.current) = fecha_limite < en
  def cubre?(numero) = numero.between?(rango_inicial, rango_final)
  def disponibles(ultimo_numero) = [ rango_final - [ ultimo_numero, rango_inicial - 1 ].max, 0 ].max
  def dias_para_vencer(en: Date.current) = (fecha_limite - en).to_i

  def por_vencer?(ultimo_numero, en: Date.current)
    dias_para_vencer(en:) < DIAS_AVISO || disponibles(ultimo_numero) < DISPONIBLES_AVISO
  end
end
