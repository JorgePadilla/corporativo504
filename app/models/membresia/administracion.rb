# Frente dueño: admin (docs/CONTRATOS.md). Lo que ese frente agrega a Membresia,
# para no editar app/models/membresia.rb.
module Membresia::Administracion
  extend ActiveSupport::Concern

  # Membresia no es tenant: toda consulta de la administración se limita a mano a una empresa.
  included do
    scope :de_empresa, ->(empresa) { where(empresa_id: empresa.id) }
  end
end
