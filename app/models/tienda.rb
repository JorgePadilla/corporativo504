class Tienda < ApplicationRecord
  include Tienda::Administracion

  acts_as_tenant :empresa

  has_many :cajas, dependent: :restrict_with_error
  has_many :bodegas, dependent: :restrict_with_error
  has_one :caja_chica, dependent: :restrict_with_error
  has_many :facturas, dependent: :restrict_with_error

  enum :plan, { basico: "basico", pro: "pro", total: "total" }, prefix: :plan, validate: true

  validates :nombre, presence: true
  valida_booleano :activa
  validates :establecimiento, format: { with: /\A\d{3}\z/ }
  validates_uniqueness_to_tenant :establecimiento

  scope :activas, -> { where(activa: true) }

  # ¿Está activo el módulo? tiendas.modulos = {"inventario" => true, ...}
  def modulo?(nombre) = modulos.to_h[nombre.to_s] == true
end
