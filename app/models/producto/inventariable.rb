# Frente dueño: inventario (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Producto,
# para no editar app/models/producto.rb (que es de la fundación).
module Producto::Inventariable
  extend ActiveSupport::Concern
end
