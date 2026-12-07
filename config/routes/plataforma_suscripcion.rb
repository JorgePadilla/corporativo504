# Frente plataforma-suscripciones: la suscripción de la empresa y sus pagos (USD). Dibujado dentro de
# resources :empresas en config/routes/plataforma.rb: /plataforma/empresas/:empresa_id/suscripcion.
resource :suscripcion, only: %i[show new create edit update] do
  patch :suspender
  patch :reactivar
  resources :pagos, only: :create, controller: "pagos_suscripcion"
end
