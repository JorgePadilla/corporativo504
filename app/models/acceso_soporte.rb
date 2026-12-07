# Bitácora de "Entrar como soporte": un usuario plataforma entra a una empresa como admin temporal (1 hora), con motivo.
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

  private
    def solo_usuarios_plataforma
      errors.add(:usuario, "debe ser un usuario plataforma") unless usuario&.plataforma?
    end
end
