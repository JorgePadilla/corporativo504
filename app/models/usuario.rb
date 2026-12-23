# Global (sin empresa_id): un correo para todo el sistema. Ver Membresia.
class Usuario < ApplicationRecord
  include Usuario::Administracion
  include Usuario::PinAutorizacion

  CLAVE_MINIMA = 8

  has_secure_password

  has_many :sesiones_usuario, class_name: "SesionUsuario", dependent: :destroy
  has_many :membresias, dependent: :destroy
  has_many :empresas, through: :membresias
  has_many :accesos_soporte, class_name: "AccesoSoporte", dependent: :restrict_with_error

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :nombre, presence: true
  valida_booleano :activo, :plataforma
  validates :email, presence: true, uniqueness: { case_sensitive: false },
                    format: { with: URI::MailTo::EMAIL_REGEXP }
  # allow_nil: guardar otros campos no exige escribir la contraseña de nuevo.
  validates :password, length: { minimum: CLAVE_MINIMA }, allow_nil: true

  # Desactivar a un usuario cierra todas sus sesiones de login.
  after_update :cerrar_sesiones, if: -> { saved_change_to_activo?(from: true, to: false) }

  # Invitaciones (docs/DECISIONES.md, 9 de diciembre de 2026). clave_creada_at NULL = invitación pendiente: la cuenta
  # tiene una contraseña al azar que nadie conoce. Cualquier contraseña escogida por la persona (seeds,
  # plataforma:crear_usuario, "¿Olvidó su contraseña?", la invitación) la marca sola; la alta usa clave_al_azar!.
  INVITACION_VIGENCIA = 72.hours
  generates_token_for :invitacion, expires_in: INVITACION_VIGENCIA do
    password_salt&.last(10) # al crear la contraseña cambia la sal: el enlace deja de servir
  end
  before_save :marcar_clave_creada, if: :will_save_change_to_password_digest?

  scope :activos, -> { where(activo: true) }

  # Membresías con las que puede entrar: activas, de empresas activas y, si están limitadas a una tienda,
  # con esa tienda activa y de la misma empresa (si la tienda no aparece, se niega: nunca se abre a todas).
  # Tienda es tenant: se consulta en SQL para no necesitar empresa fijada.
  def membresias_vigentes
    membresias.activas.joins(:empresa).merge(Empresa.activas)
              .where(<<~SQL.squish, true)
                membresias.tienda_id IS NULL OR EXISTS (
                  SELECT 1 FROM tiendas t
                  WHERE t.id = membresias.tienda_id AND t.empresa_id = membresias.empresa_id AND t.activa = ?)
              SQL
              .includes(:empresa).order("empresas.razon_social")
  end

  def pendiente_de_invitacion? = clave_creada_at.nil?

  # Contraseña al azar para una cuenta nueva que crea su contraseña con la invitación: queda pendiente.
  def clave_al_azar!
    @clave_al_azar = true
    self.password = SecureRandom.base58(32)
  end

  private
    def cerrar_sesiones = sesiones_usuario.destroy_all

    def marcar_clave_creada
      self.clave_creada_at = @clave_al_azar ? nil : Time.current
      @clave_al_azar = false
    end
end
