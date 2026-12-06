# Vista v_cierre_sesion (solo lectura). Sumas por forma de pago: solo facturas 01 emitidas.
#
# Dos cifras de efectivo esperado, las dos de SQL (pick, sum y el lector Ruby coinciden):
#   efectivo_esperado_calculado_centavos  fondo + efectivo − devoluciones_efectivo + neto_movimientos, en vivo.
#                                         El cuadre de un turno abierto y el cierre usan esta.
#   efectivo_esperado_guardado_centavos   lo que se guardó en sesiones_caja al cerrar (nil si está abierta).
#                                         Los reportes de diferencias usan esta y diferencia_centavos (guardada):
#                                         lo que pase después del cierre (una anulación) no cambia el cuadre.
class CierreSesion < ApplicationRecord
  include CierreSesion::Reporte

  self.table_name = "v_cierre_sesion"
  self.primary_key = "sesion_id"

  acts_as_tenant :empresa

  belongs_to :sesion_caja, foreign_key: :sesion_id
  belongs_to :caja
  belongs_to :tienda
  belongs_to :usuario

  attribute :fecha, :date # date(abierta_at, '-6 hours'): SQLite la devuelve como texto

  def readonly? = true
end
