# Frente: contabilidad (módulo por empresa, docs/DECISIONES.md del 23 de diciembre de 2026). Controladores en
# Contabilidad:: (app/controllers/contabilidad/), rutas bajo /contabilidad. contabilidad_root lo usa el menú.
#
#   contabilidad_partidas_path                         # partidas (manuales y automáticas)
#   contabilidad_diario_path(desde:, hasta:, format: :xlsx)   # también :pdf; igual mayor (cuenta_id) y balanza
scope "contabilidad", module: "contabilidad", as: "contabilidad" do
  get "/", to: "panel#show", as: :root
  resources :cuentas, only: %i[index new create edit update]
  resources :enlaces, only: :index
  patch "enlaces", to: "enlaces#update", as: :actualizar_enlaces
  resources :partidas do
    member do
      post :contabilizar
      post :revertir
    end
  end
  resources :periodos, only: :index
  get "diario", to: "diario#show", as: :diario
  get "mayor", to: "mayor#show", as: :mayor
  get "balanza", to: "balanza#show", as: :balanza
end
