# Global (sin empresa_id): un correo para todo el sistema. Ver Membresia.
class Usuario < ApplicationRecord
  include Usuario::Administracion

  has_secure_password

  has_many :sesiones_usuario, class_name: "SesionUsuario", dependent: :destroy
  has_many :membresias, dependent: :destroy
  has_many :empresas, through: :membresias

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :nombre, presence: true
  validates :email, presence: true, uniqueness: { case_sensitive: false },
                    format: { with: URI::MailTo::EMAIL_REGEXP }

  scope :activos, -> { where(activo: true) }

  # Membresías con las que puede entrar: activas y de empresas activas.
  def membresias_vigentes
    membresias.activas.joins(:empresa).merge(Empresa.activas).includes(:empresa).order("empresas.razon_social")
  end
end
