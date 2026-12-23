# Cada frente tiene su archivo en config/routes/<frente>.rb (docs/CONTRATOS.md).
# Este archivo es de la fundación: no se edita en los frentes.
Rails.application.routes.draw do
  draw(:auth)
  draw(:invitaciones)
  draw(:plataforma)
  draw(:fiscal)
  draw(:pos)
  draw(:caja)
  draw(:inventario)
  draw(:admin)
  draw(:reportes)
  draw(:contabilidad)

  # Health check para kamal-proxy y monitoreo.
  get "up" => "rails/health#show", as: :rails_health_check

  root "panel#show"
end
