# Frente dueño: fiscal (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a SerieDocumento,
# para no editar app/models/serie_documento.rb (que es de la fundación).
module SerieDocumento::Numeracion
  extend ActiveSupport::Concern
end
