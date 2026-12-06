# Vista v_cierre_sesion (solo lectura). Sumas por forma de pago: solo facturas 01 emitidas.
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

  # Fondo + ventas en efectivo − devoluciones en efectivo (NC 06) + entradas − salidas.
  def efectivo_esperado_centavos
    fondo_inicial_centavos + efectivo - devoluciones_efectivo + neto_movimientos
  end
end
