# Frente dueño: pos (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Pago,
# para no editar app/models/pago.rb (que es de la fundación).
module Pago::Cobro
  extend ActiveSupport::Concern
end
