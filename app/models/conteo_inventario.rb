# Conteo físico de una bodega con la pistola: se abre, se escanea (conteo_lineas suma lo contado por producto), se cierra
# (cada línea guarda la existencia del sistema en ese momento; lo no contado cuenta como 0) y un admin lo aplica, que
# convierte cada diferencia en un ajuste de kardex con la referencia CONTEO-<id>. Cancelado no toca el inventario.
class ConteoInventario < ApplicationRecord
  self.table_name = "conteos_inventario"

  acts_as_tenant :empresa

  belongs_to :bodega
  belongs_to :iniciado_por, class_name: "Usuario"
  belongs_to :aplicado_por, class_name: "Usuario", optional: true
  has_many :lineas, class_name: "ConteoLinea", dependent: :destroy

  enum :estado, { abierto: "abierto", cerrado: "cerrado", aplicado: "aplicado", cancelado: "cancelado" },
       prefix: :estado, validate: true

  validates :nota, length: { maximum: 1_000 }

  def referencia = "CONTEO-#{id}"
end
