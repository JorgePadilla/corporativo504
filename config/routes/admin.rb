# Frente: admin. Controladores en el módulo Admin:: (app/controllers/admin/), rutas bajo /admin.
# admin_root lo usan el menú y EmpresaActiva: no cambie su nombre.
scope "admin", module: "admin", as: "admin" do
  get "/", to: "inicio#show", as: :root

  # Usuarios = membresías de la empresa activa (el usuario es global; aquí solo se maneja su membresía).
  resources :membresias, path: "usuarios", only: %i[index new create edit update] do
    patch :estado, on: :member
    post :reenviar_invitacion, on: :member # cuenta pendiente (frente correo-invitaciones)
  end
  resources :tiendas, only: %i[index new create edit update]
  resources :cajas, only: %i[index new create edit update] do
    # La bodega asignada se desactivó (p. ej. al bajar de plan Pro a Básico): reactivarla sin el módulo inventario.
    patch :reactivar_bodega, on: :member
  end
  resources :cai_rangos, path: "cai", only: %i[index new create edit update] do
    patch :estado, on: :member
    # Mover la serie de la caja a rango_inicial - 1 de un CAI vigente que no continúa su numeración.
    patch :ajustar_numeracion, on: :member
  end
  resource :emisor, only: %i[show edit update], controller: "emisor"
  # Formato (QR o Code 128) y tamaño de las etiquetas de productos.
  resource :etiquetas, only: %i[show update], controller: "etiquetas"
  # Límite de descuento sin autorización (% de la ganancia) y quién tiene PIN para autorizar.
  resource :descuentos, only: %i[show update], controller: "descuentos"
end
