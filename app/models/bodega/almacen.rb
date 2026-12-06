# Frente dueño: inventario (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Bodega,
# para no editar app/models/bodega.rb (que es de la fundación).
module Bodega::Almacen
  extend ActiveSupport::Concern

  included do
    scope :ordenadas, -> { order(:nombre, :id) }
  end

  # "Bodega Centro · Tienda Centro" (para escoger bodega cuando hay varias tiendas).
  def nombre_con_tienda = [ nombre, tienda&.nombre ].compact.join(" · ")
end
