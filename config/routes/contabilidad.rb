# Frente: contabilidad (módulo por empresa, docs/DECISIONES.md del 23 de diciembre de 2026). Controladores en
# Contabilidad:: (app/controllers/contabilidad/), rutas bajo /contabilidad. contabilidad_root lo usa el menú.
#
#   contabilidad_partidas_path                         # partidas (manuales y automáticas)
#   contabilidad_diario_path(desde:, hasta:, format: :xlsx)   # también :pdf; igual mayor (cuenta_id) y balanza
#   contabilidad_diario_path(vista: "resumido")              # resumido por día y fuente
#   contabilidad_cuadre_path(periodo_id:, tienda_id:)          # "que todo cuadre" del mes
#   contabilidad_barrido_path (POST), contabilidad_apertura_path, cerrar_contabilidad_periodo_path(periodo)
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
  resources :periodos, only: :index do
    member do
      post :cerrar
      post :reabrir
    end
  end
  post "barrido", to: "barridos#create", as: :barrido
  get "cuadre", to: "cuadre#show", as: :cuadre
  resource :apertura, only: %i[show create], controller: "apertura"
  get "diario", to: "diario#show", as: :diario
  get "mayor", to: "mayor#show", as: :mayor
  get "balanza", to: "balanza#show", as: :balanza
end

# Fase 4: bancos. contabilidad_cuentas_bancarias_path, new_contabilidad_cuenta_bancaria_movimiento_bancario_path(cuenta, tipo:),
# new_contabilidad_cuenta_bancaria_conciliacion_bancaria_path(cuenta), anular_contabilidad_movimiento_bancario_path(mov)
scope "contabilidad", module: "contabilidad", as: "contabilidad" do
  resources :cuentas_bancarias, path: "bancos", only: %i[index show new create edit update] do
    resources :movimientos_bancarios, path: "movimientos", only: %i[new create]
    resources :conciliaciones_bancarias, path: "conciliaciones", only: %i[new create show] do
      member { post :cerrar }
    end
  end
  resources :movimientos_bancarios, path: "movimientos-bancarios", only: [] do
    member { post :anular }
  end
end
