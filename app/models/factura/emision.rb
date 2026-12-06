# Frente dueño: fiscal (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Factura,
# para no editar app/models/factura.rb (que es de la fundación).
module Factura::Emision
  extend ActiveSupport::Concern
end
