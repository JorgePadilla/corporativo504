# Tenant. No lleva acts_as_tenant: es el tenant.
class Empresa < ApplicationRecord
  include Empresa::Administracion
  include Empresa::Contabilidad

  has_many :tiendas, dependent: :restrict_with_error
  has_many :membresias, dependent: :restrict_with_error
  has_many :usuarios, through: :membresias
  # Datos de la plataforma (consola super admin): no son tenant.
  has_one :suscripcion, dependent: :restrict_with_error
  has_many :pagos_suscripcion, class_name: "PagoSuscripcion", dependent: :restrict_with_error
  has_many :accesos_soporte, class_name: "AccesoSoporte", dependent: :restrict_with_error
  has_many :bitacora_plataforma, class_name: "BitacoraPlataforma", dependent: :restrict_with_error

  # Etiquetas de productos: QR (pistola 2D, por defecto) o Code 128 (pistolas 1D viejas), y el tamaño del rollo en mm.
  enum :formato_etiqueta, { qr: "qr", code128: "code128" }, prefix: :etiqueta, validate: true
  # 100x150 es la de 4"×6" (impresora grande). Al imprimir se puede escoger otro tamaño; este es el que viene marcado.
  enum :tamano_etiqueta, { "50x25" => "50x25", "100x50" => "100x50", "100x150" => "100x150" },
       prefix: :etiqueta, validate: true

  # Clave para imprimir el costo cifrado en la etiqueta: 10 letras distintas; la 1.ª es el dígito 1, ..., la 10.ª el 0.
  normalizes :clave_costo, with: ->(clave) { clave.to_s.strip.upcase.presence }
  validates :clave_costo, format: { with: /\A[A-Z]{10}\z/, message: "debe tener 10 letras sin tilde" }, allow_nil: true
  validate :clave_costo_sin_repetidas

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

  # Costo cifrado para la etiqueta: L 1,750.00 => "AGEJ" con la clave "ABCDEFGHIJ" (solo lempiras enteros).
  # nil si la empresa no tiene clave.
  def costo_en_clave(centavos)
    return if clave_costo.blank?

    (centavos.to_i / 100).to_s.chars.map { |d| clave_costo[(d.to_i + 9) % 10] }.join
  end

  private
    def clave_costo_sin_repetidas
      return if clave_costo.blank? || clave_costo.chars.uniq.size == clave_costo.size

      errors.add(:clave_costo, "no puede repetir letras")
    end
end
