# Frente dueño: fiscal (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a FacturaItem,
# para no editar app/models/factura_item.rb (que es de la fundación).
module FacturaItem::Linea
  extend ActiveSupport::Concern
end
