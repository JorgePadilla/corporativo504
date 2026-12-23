# Bitácora de la consola plataforma: qué hizo un usuario plataforma sobre una empresa (activar o pausar la contabilidad,
# ...). Solo se agregan filas. Dato de la plataforma: no lleva acts_as_tenant (como AccesoSoporte).
#
#   BitacoraPlataforma.registrar!(usuario: Current.usuario, empresa:, accion: "contabilidad_activada",
#                                 detalle: { desde: "2026-12-01" }, ip_address: request.remote_ip)
class BitacoraPlataforma < ApplicationRecord
  self.table_name = "bitacora_plataforma"

  ACCIONES = %w[contabilidad_activada contabilidad_pausada contabilidad_reanudada].freeze

  belongs_to :usuario
  belongs_to :empresa, optional: true

  validates :accion, inclusion: { in: ACCIONES }
  validate :solo_usuarios_plataforma

  scope :recientes, -> { order(created_at: :desc, id: :desc) }

  def self.registrar!(usuario:, accion:, empresa: nil, detalle: {}, ip_address: nil)
    create!(usuario:, empresa:, accion:, detalle:, ip_address:)
  end

  def readonly? = persisted? || super

  private
    def solo_usuarios_plataforma
      errors.add(:usuario, "debe ser un usuario plataforma") unless usuario&.plataforma?
    end
end
