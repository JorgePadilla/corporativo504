# Tenant. No lleva acts_as_tenant: es el tenant.
class Empresa < ApplicationRecord
  include Empresa::Administracion

  has_many :tiendas, dependent: :restrict_with_error
  has_many :membresias, dependent: :restrict_with_error
  has_many :usuarios, through: :membresias
  # Datos de la plataforma (consola super admin): no son tenant.
  has_one :suscripcion, dependent: :restrict_with_error
  has_many :pagos_suscripcion, class_name: "PagoSuscripcion", dependent: :restrict_with_error
  has_many :accesos_soporte, class_name: "AccesoSoporte", dependent: :restrict_with_error

  # Etiquetas de productos: QR (pistola 2D, por defecto) o Code 128 (pistolas 1D viejas), y el tamaño del rollo en mm.
  enum :formato_etiqueta, { qr: "qr", code128: "code128" }, prefix: :etiqueta, validate: true
  enum :tamano_etiqueta, { "50x25" => "50x25", "100x50" => "100x50" }, prefix: :etiqueta, validate: true

  normalizes :rtn, with: ->(rtn) { rtn.to_s.gsub(/\D/, "").presence }

  validates :razon_social, presence: true
  valida_booleano :activa
  validates :rtn, length: { is: 14 }, uniqueness: true, allow_nil: true

  scope :activas, -> { where(activa: true) }

  # Emisor de invoicehn (Art. 10 num. 1). branch_address = dirección de la tienda.
  def emisor(tienda: nil)
    Invoicehn::Issuer.new(rtn: rtn.to_s, legal_name: razon_social, trade_name: nombre_comercial.presence || razon_social,
                          headquarters_address: direccion, phone: telefono, email: email,
                          branch_address: tienda&.direccion)
  end

  def nombre_visible = nombre_comercial.presence || razon_social
end
