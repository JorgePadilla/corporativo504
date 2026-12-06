# Frente dueño: caja (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a MovimientoCaja,
# para no editar app/models/movimiento_caja.rb (que es de la fundación).
module MovimientoCaja::Registro
  extend ActiveSupport::Concern
end
