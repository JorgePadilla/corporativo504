# Bitácora de "Entrar como soporte" (docs/DECISIONES.md, 12 de diciembre de 2026): un usuario plataforma entra a una
# empresa como admin temporal (1 hora), con motivo. Lo que hace adentro queda a su nombre (Current.usuario).
# Dato de la plataforma: no lleva acts_as_tenant.
class AccesoSoporte < ApplicationRecord
  DURACION = 1.hour

  belongs_to :usuario
  belongs_to :empresa

  normalizes :motivo, with: ->(motivo) { motivo.to_s.squish }

  validates :motivo, presence: true, length: { maximum: 500 }
  validates :inicio_at, presence: true
  validate :solo_usuarios_plataforma

  scope :recientes, -> { order(inicio_at: :desc, id: :desc) }

  def expira_at = inicio_at + DURACION

  # Sirve para entrar mientras no se haya cerrado ni pasado la hora, el usuario siga siendo plataforma y activo, y la
  # empresa esté activa.
  def vigente?(ahora = Time.current)
    fin_at.nil? && ahora < expira_at && usuario.plataforma? && usuario.activo? && empresa.activa?
  end

  # Anota el fin una sola vez: al salir, al cerrar sesión o al notar que venció (entonces, la hora en que venció).
  def cerrar!(ahora = Time.current)
    update!(fin_at: [ ahora, expira_at ].min) if fin_at.nil?
  end

  private
    def solo_usuarios_plataforma
      errors.add(:usuario, "debe ser un usuario plataforma") unless usuario&.plataforma?
    end
end
