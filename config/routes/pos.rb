# Frente: pos. Controladores en el módulo Pos:: (app/controllers/pos/), rutas bajo /pos.
# pos_root (escoger caja) lo usan el menú y EmpresaActiva. pos_venta_path(caja) es ruta congelada entre frentes
# (docs/CONTRATOS.md): caja redirige ahí al abrir.
scope "pos", module: "pos", as: "pos" do
  get "/", to: "cajas#index", as: :root
  get "cajas/:caja_id", to: "ventas#show", as: :venta
  get "cajas/:caja_id/productos", to: "productos#index", as: :productos
  post "cajas/:caja_id/cobros", to: "cobros#create", as: :cobros
  post "cajas/:caja_id/cotizaciones", to: "cotizaciones#create", as: :caja_cotizaciones
  post "cajas/:caja_id/recibos", to: "recibos#create", as: :caja_recibos
  get "clientes", to: "clientes#index", as: :clientes
  # Mi PIN de autorización (admin y supervisor): autoriza descuentos que pasan del límite en la caja de otro.
  resource :pin, only: %i[show update]

  resources :cotizaciones, only: %i[index show] do
    member do
      get :imprimir
      post :cancelar
    end
  end

  # Recibos sin CAI: se cobran en caja y se convierten en factura (una por recibo).
  resources :recibos, only: %i[index show] do
    member do
      get :imprimir
      post :facturar
      post :anular
    end
  end
end
