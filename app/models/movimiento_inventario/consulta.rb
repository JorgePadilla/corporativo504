# Frente dueño: inventario (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a MovimientoInventario,
# para no editar app/models/movimiento_inventario.rb (que es de la fundación).
module MovimientoInventario::Consulta
  extend ActiveSupport::Concern
end
