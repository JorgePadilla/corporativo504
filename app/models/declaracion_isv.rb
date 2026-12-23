# Declaración del ISV del mes guardada como presentada (docs/DECISIONES.md, contabilidad fase 5): la foto del borrador
# (Contabilidad::BorradorIsv) el día que el contador la presentó en la Oficina Virtual del SAR. No cambia ni se borra; si el
# resultado es negativo, el saldo a favor pasa al mes siguiente.
class DeclaracionIsv < ApplicationRecord
  acts_as_tenant :empresa

  belongs_to :usuario, optional: true

  validates :anio, :mes, :presentada_at, presence: true
  validates_uniqueness_to_tenant :mes, scope: :anio, message: "ya tiene su declaración presentada"

  def self.del(fecha) = find_by(anio: fecha.year, mes: fecha.month)

  def fecha = Date.new(anio, mes, 1)
  def saldo_a_favor_centavos = [ -resultado_centavos, 0 ].max
  def a_pagar_centavos = [ resultado_centavos, 0 ].max
end
