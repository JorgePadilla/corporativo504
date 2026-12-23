# Módulo de contabilidad de la empresa (docs/DECISIONES.md, 23 de diciembre de 2026): activar con la fecha de inicio,
# pausar y reanudar. Dibujado dentro de resources :empresas en config/routes/plataforma.rb:
# /plataforma/empresas/:empresa_id/contabilidad.
resource :contabilidad, only: %i[show create], controller: "contabilidades" do
  patch :pausar
  patch :reanudar
end
