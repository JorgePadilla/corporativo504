# Turno de caja. Una sola abierta por caja (índice único parcial una_sesion_abierta).
class SesionCaja < ApplicationRecord
  include SesionCaja::Cuadre

  self.table_name = "sesiones_caja"

  acts_as_tenant :empresa

  belongs_to :caja
  belongs_to :usuario
  belongs_to :supervisor, class_name: "Usuario", optional: true
  has_many :movimientos_caja, class_name: "MovimientoCaja", dependent: :restrict_with_error
  has_many :facturas, dependent: :restrict_with_error
  has_one :cierre, class_name: "CierreSesion", foreign_key: :sesion_id

  validates :fondo_inicial_centavos, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :abierta, -> { where(cerrada_at: nil) }
  scope :cerradas, -> { where.not(cerrada_at: nil) }

  before_validation { self.abierta_at ||= Time.current }

  def abierta? = cerrada_at.nil?
end
