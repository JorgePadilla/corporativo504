# Frente: plataforma (lo construye el frente admin). Controladores en Plataforma:: (app/controllers/plataforma/),
# rutas bajo /plataforma. plataforma_root lo usan el menú y EmpresaActiva: no cambie su nombre.
scope "plataforma", module: "plataforma", as: "plataforma" do
  get "/", to: "empresas#index", as: :root

  resources :empresas, only: %i[new create show edit update] do
    patch :estado, on: :member
    resources :tiendas, only: %i[new create edit update]
    resources :admins, path: "administradores", controller: "administradores", only: %i[new create]
  end
end
