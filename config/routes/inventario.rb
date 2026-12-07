# Frente: inventario. Controladores en el módulo Inventario:: (app/controllers/inventario/), rutas bajo /inventario.
# inventario_root es el catálogo de productos (lo usan el menú y EmpresaActiva).
scope "inventario", module: "inventario", as: "inventario" do
  get "/", to: "productos#index", as: :root

  resources :productos, except: %i[ show destroy ] do
    resource :kardex, only: :show, controller: "kardex"
  end
  resources :bodegas, except: %i[ show destroy ]
  resources :existencias, only: :index
  resources :compras, only: %i[ index new create show ] do
    get :foto, on: :member # la foto de la factura del proveedor, autorizada (sin rutas públicas de Active Storage)
  end
  resources :consumos, only: %i[ index new create show ] # órdenes de consumo interno
  resources :servicios, only: [] do
    resource :receta, only: %i[ edit update ], controller: "recetas"
  end
  resources :traslados, only: %i[ new create ]
  resources :ajustes, only: %i[ new create ]
end
