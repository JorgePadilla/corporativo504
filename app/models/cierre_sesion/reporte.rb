# Frente dueño: reportes (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a CierreSesion,
# para no editar app/models/cierre_sesion.rb (que es de la fundación).
#
# Las diferencias de caja usan lo GUARDADO al cerrar (efectivo_esperado_guardado_centavos y diferencia_centavos),
# nunca el calculado en vivo: una anulación posterior no cambia el cuadre de ese turno.
module CierreSesion::Reporte
  extend ActiveSupport::Concern

  included do
    scope :de_tiendas, ->(tiendas) { where(tienda_id: tiendas) }
    scope :abiertas_en, ->(fechas) { where(fecha: fechas) }               # por fecha de apertura (hora de Honduras)
    scope :cerradas_en, ->(rango) { where(cerrada_at: rango) }            # rango de Reportes::Periodo
    scope :con_diferencia_guardada, -> { where.not(cerrada_at: nil).where.not(diferencia_centavos: nil) }
  end

  def cerrada? = cerrada_at.present?
  def faltante? = diferencia_centavos.to_i.negative?
  def sobrante? = diferencia_centavos.to_i.positive?
end
