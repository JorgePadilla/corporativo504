# Punto de emisión del SAR. bodega = de dónde descuenta stock la venta.
class Caja < ApplicationRecord
  include Caja::Administracion

  acts_as_tenant :empresa

  belongs_to :tienda
  belongs_to :bodega
  has_many :sesiones_caja, class_name: "SesionCaja", dependent: :restrict_with_error
  has_many :cai_rangos, dependent: :restrict_with_error
  has_many :series_documento, class_name: "SerieDocumento", dependent: :restrict_with_error

  validates :nombre, presence: true
  valida_booleano :activa
  validates :punto_emision, format: { with: /\A\d{3}\z/ }, uniqueness: { scope: :tienda_id }
  validate :tienda_y_bodega_de_la_empresa

  scope :activas, -> { where(activa: true) }

  def sesion_abierta = sesiones_caja.abierta.first

  # "000-001-01": establecimiento - punto de emisión - tipo de documento (identificador de invoicehn).
  def identificador(tipo_documento = "01")
    codigo = CaiRango.tipo_documentos.fetch(tipo_documento.to_s, tipo_documento.to_s)
    "#{tienda.establecimiento}-#{punto_emision}-#{codigo}"
  end

  private
    def tienda_y_bodega_de_la_empresa
      errors.add(:tienda, :invalid) if tienda && tienda.empresa_id != empresa_id
      errors.add(:bodega, :invalid) if bodega && bodega.empresa_id != empresa_id
    end
end
