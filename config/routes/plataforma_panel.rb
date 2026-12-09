# Frente plataforma-panel: usuarios de la empresa y aplicar el plan a todas sus tiendas. Dibujado dentro de
# resources :empresas en config/routes/plataforma.rb. El panel de ingresos (plataforma_root) y la lista de empresas
# (index) los agrega este frente en config/routes/plataforma.rb.
resources :usuarios, only: :index do
  post :reenviar_invitacion, on: :member # :id = membresía de la empresa (frente correo-invitaciones)
end
patch :aplicar_plan, to: "empresas#aplicar_plan"
