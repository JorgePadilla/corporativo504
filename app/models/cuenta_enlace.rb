# Qué cuenta usa cada partida automática (clave de Contabilidad::CatalogoBase::ENLACES), para toda la empresa
# (tienda_id nil) o para una tienda (gana sobre la general).
#
#   CuentaEnlace.cuenta!(:caja, tienda: tienda)   # => CuentaContable
class CuentaEnlace < ApplicationRecord
  acts_as_tenant :empresa

  belongs_to :tienda, optional: true
  belongs_to :cuenta_contable

  validates :clave, inclusion: { in: ->(_) { Contabilidad::CatalogoBase::ENLACES.keys.map(&:to_s) } }
  validates_uniqueness_to_tenant :clave, scope: :tienda_id
  validate :cuenta_de_movimiento

  class Faltante < StandardError; end

  def self.cuenta!(clave, tienda: nil)
    enlaces = where(clave: clave.to_s, tienda_id: [ tienda&.id, nil ].uniq).includes(:cuenta_contable).to_a
    enlace = enlaces.find { |e| tienda && e.tienda_id == tienda.id } || enlaces.find { |e| e.tienda_id.nil? }
    raise Faltante, "Falta la cuenta de enlace «#{clave}» (Contabilidad → Cuentas de enlace)." unless enlace

    enlace.cuenta_contable
  end

  private
    def cuenta_de_movimiento
      errors.add(:cuenta_contable, "debe ser una cuenta de movimiento activa") unless cuenta_contable&.acepta_movimiento? && cuenta_contable.activa?
    end
end
