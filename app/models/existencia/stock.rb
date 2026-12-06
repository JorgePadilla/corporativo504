# Frente dueño: inventario (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Existencia,
# para no editar app/models/existencia.rb (que es de la fundación).
module Existencia::Stock
  extend ActiveSupport::Concern
end
