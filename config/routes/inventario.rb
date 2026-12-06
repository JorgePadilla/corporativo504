# Frente: inventario. Controladores en el módulo Inventario:: (app/controllers/inventario/), rutas bajo /inventario.
# inventario_root es el catálogo de productos (lo usan el menú y EmpresaActiva).
scope "inventario", module: "inventario", as: "inventario" do
  get "/", to: "productos#index", as: :root

  resources :productos, except: %i[ show destroy ] do
    resource :kardex, only: :show, controller: "kardex"
  end
  resources :bodegas, except: %i[ show destroy ]
  resources :existencias, only: :index
  resources :compras, only: %i[ new create ]
  resources :traslados, only: %i[ new create ]
  resources :ajustes, only: %i[ new create ]
end
