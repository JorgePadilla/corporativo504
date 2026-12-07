# Frente plataforma-implementacion: la implementación pactada (L) y sus abonos. Dibujado dentro de
# resources :empresas en config/routes/plataforma.rb: /plataforma/empresas/:empresa_id/implementacion.
resource :implementacion, only: %i[show edit update] do
  resources :abonos, only: :create, controller: "pagos_implementacion"
end
