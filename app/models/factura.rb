# Factura (01), Nota de Crédito (06) o Nota de Débito (07). documento = Invoicehn::Invoice#to_h.
# Se crea solo por la emisión de invoicehn (Factura::Emision); nunca se borra (anular = estado).
class Factura < ApplicationRecord
  include Factura::Emision

  acts_as_tenant :empresa

  belongs_to :tienda
  belongs_to :sesion_caja
  belongs_to :cai_rango
  belongs_to :cliente, optional: true
  belongs_to :usuario
  belongs_to :factura_referencia, class_name: "Factura", optional: true
  has_many :notas, class_name: "Factura", foreign_key: :factura_referencia_id, dependent: :restrict_with_error
  has_many :items, class_name: "FacturaItem", dependent: :destroy
  has_many :pagos, dependent: :destroy

  enum :tipo_documento, CaiRango::TIPOS_DOCUMENTO, validate: true
  enum :estado, { emitida: "emitida", anulada: "anulada" }, validate: true

  validates :numero, format: { with: /\A\d{3}-\d{3}-\d{2}-\d{8}\z/ }
  validates_uniqueness_to_tenant :numero
  validates :total_centavos, numericality: { only_integer: true }
  validates :documento, presence: true
  validates :anulada_at, :motivo_anulacion, presence: true, if: :anulada?

  def isv_centavos = isv15_centavos + isv18_centavos
end
