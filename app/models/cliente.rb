class Cliente < ApplicationRecord
  include Cliente::Facturable

  acts_as_tenant :empresa

  has_many :facturas, dependent: :restrict_with_error

  enum :tipo, { contribuyente: "contribuyente", exonerado: "exonerado" }, prefix: :tipo, validate: true

  normalizes :rtn, with: ->(rtn) { rtn.to_s.gsub(/\D/, "").presence }

  validates :nombre, presence: true
  validates :rtn, length: { is: 14 }, allow_nil: true
  validates_uniqueness_to_tenant :rtn, allow_nil: true
end
