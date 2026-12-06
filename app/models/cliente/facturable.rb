# Frente dueño: pos (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Cliente,
# para no editar app/models/cliente.rb (que es de la fundación).
module Cliente::Facturable
  extend ActiveSupport::Concern
end
