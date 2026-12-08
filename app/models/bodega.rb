class Bodega < ApplicationRecord
  include Bodega::Almacen

  acts_as_tenant :empresa

  belongs_to :tienda
  has_many :existencias, dependent: :restrict_with_error
  has_many :conteos, class_name: "ConteoInventario", dependent: :restrict_with_error
  has_many :movimientos_inventario, class_name: "MovimientoInventario", dependent: :restrict_with_error

  validates :nombre, presence: true
  valida_booleano :activa

  scope :activas, -> { where(activa: true) }
end
