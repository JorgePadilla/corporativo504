# Frente plataforma-panel: usuarios de la empresa y aplicar el plan a todas sus tiendas. Dibujado dentro de
# resources :empresas en config/routes/plataforma.rb. El panel de ingresos (plataforma_root) y la lista de empresas
# (index) los agrega este frente en config/routes/plataforma.rb.
resources :usuarios, only: :index
patch :aplicar_plan, to: "empresas#aplicar_plan"
