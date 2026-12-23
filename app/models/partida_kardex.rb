# Qué partida contabilizó cada movimiento del kardex y por cuánto (Contabilidad::ValorKardex), con la tienda de su
# bodega. Un movimiento se contabiliza una sola vez (índice único); partida nil = no mueve la contabilidad (traslado
# entre bodegas de la misma tienda). No cambian ni se borran (triggers). La escribe Contabilidad::Fuentes::Base.
class PartidaKardex < ApplicationRecord
  self.table_name = "partidas_kardex"

  acts_as_tenant :empresa

  belongs_to :partida, optional: true
  belongs_to :movimiento_inventario
  belongs_to :tienda

  def readonly? = persisted?
end
