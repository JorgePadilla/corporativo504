# Frente: plataforma (lo construye el frente admin). Controladores en Plataforma:: (app/controllers/plataforma/),
# rutas bajo /plataforma. plataforma_root lo usan el menú y EmpresaActiva: no cambie su nombre.
# Consola de super admin (9 de diciembre de 2026): cada frente tiene su archivo plataforma_<frente>.rb, dibujado aquí
# dentro de la empresa, para que los frentes no choquen (docs/CONTRATOS.md, "Consola de super admin").
scope "plataforma", module: "plataforma", as: "plataforma" do
  get "/", to: "panel#show", as: :root # panel de ingresos (frente plataforma-panel)
  resource :acceso_soporte, path: "soporte", only: :destroy # "Salir de soporte": no depende de la empresa

  resources :empresas, only: %i[index new create show edit update] do
    patch :estado, on: :member
    resources :tiendas, only: %i[new create edit update]
    resources :admins, path: "administradores", controller: "administradores", only: %i[new create]
    resource :acceso_soporte, path: "soporte", only: %i[new create] # "Entrar como soporte"

    draw(:plataforma_suscripcion)
    draw(:plataforma_implementacion)
    draw(:plataforma_panel)
    draw(:plataforma_contabilidad)
  end
end
