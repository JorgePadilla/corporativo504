# Frente: inventario. Controladores en el módulo Inventario:: (app/controllers/inventario/), rutas bajo /inventario.
# inventario_root es el catálogo de productos (lo usan el menú y EmpresaActiva).
scope "inventario", module: "inventario", as: "inventario" do
  get "/", to: "productos#index", as: :root

  resources :productos, except: %i[ show destroy ] do
    resource :kardex, only: :show, controller: "kardex"
    get :por_codigo, on: :collection # JSON para el escáner (inventario--escaner)
  end
  # Importar productos desde un CSV (solo admin): formulario y plantilla, vista previa (no escribe) y confirmación.
  get "productos/importar", to: "importaciones#new", as: :importar_productos
  post "productos/importar", to: "importaciones#vista_previa"
  get "productos/importar/plantilla", to: "importaciones#plantilla", as: :plantilla_importar_productos
  post "productos/importar/confirmar", to: "importaciones#confirmar", as: :confirmar_importar_productos
  get "productos/importar/resultado", to: "importaciones#resultado", as: :resultado_importar_productos
  resources :bodegas, except: %i[ show destroy ]
  resources :existencias, only: :index
  resources :compras, only: %i[ index new create show ] do
    get :foto, on: :member # la foto de la factura del proveedor, autorizada (sin rutas públicas de Active Storage)
  end
  resources :proveedores, only: %i[ index new create edit update ] # no se borran: se desactivan
  resources :consumos, only: %i[ index new create show ] # órdenes de consumo interno
  resources :servicios, only: [] do
    resource :receta, only: %i[ edit update ], controller: "recetas"
  end
  resources :traslados, only: %i[ new create ]
  # Etiquetas con QR o Code 128 (según la empresa): de un producto, o de lo que entró en una compra.
  get "productos/:producto_id/etiquetas", to: "etiquetas#producto", as: :producto_etiquetas
  get "compras/:compra_id/etiquetas", to: "etiquetas#compra", as: :compra_etiquetas
  resources :ajustes, only: %i[ new create ]
  # Conteo físico con la pistola (llantera): abrir, escanear (líneas en JSON), cerrar, aplicar o cancelar.
  # show.xlsx y show.pdf exportan el reporte de diferencias.
  resources :conteos, only: %i[ index new create show ] do
    member do
      patch :cerrar
      patch :aplicar
      patch :cancelar
    end
    # POST suma (codigo o producto_id, cantidad opcional); PATCH fija la cantidad de una línea (corrección manual).
    resources :lineas, only: %i[ create update ], controller: "conteo_lineas"
  end
end
