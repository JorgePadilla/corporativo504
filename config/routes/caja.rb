# Frente: caja. Controladores en el módulo Cajas:: (app/controllers/cajas/), rutas bajo /caja.
# Rutas congeladas entre frentes (docs/CONTRATOS.md): caja_root, caja_abrir(caja) y caja_cierre(sesion_caja).
scope "caja", module: "cajas", as: "caja" do
  get "/", to: "cajas#index", as: :root

  # Apertura del turno con su fondo inicial. pos manda aquí si la caja no tiene sesión abierta.
  get "cajas/:caja_id/abrir", to: "aperturas#new", as: :abrir
  post "cajas/:caja_id/abrir", to: "aperturas#create", as: :apertura

  # Turno: resumen y movimientos de efectivo (entradas y salidas con motivo).
  get "sesiones/:id", to: "sesiones#show", as: :sesion
  post "sesiones/:sesion_id/movimientos", to: "movimientos#create", as: :movimientos

  # Cierre con conteo por denominación, impresión (80 mm) y aprobación de diferencias.
  get "sesiones/:id/cierre", to: "cierres#new", as: :cierre
  post "sesiones/:id/cierre", to: "cierres#create"
  get "sesiones/:id/cierre/imprimir", to: "cierres#show", as: :imprimir_cierre
  patch "sesiones/:id/aprobacion", to: "aprobaciones#update", as: :aprobar_cierre
end

# Frente caja-chica (docs/CONTRATOS.md, "Llantera, cliente 2"): caja chica por tienda bajo /caja_chica, fuera del
# scope /caja. CajaChicaController; el reporte del periodo sale en la misma página (y en Excel: /caja_chica/:id.xlsx).
# El comprobante del gasto solo se sirve por aquí, después de autorizar: Active Storage no tiene rutas públicas.
resources :cajas_chicas, path: "caja_chica", controller: "caja_chica", only: %i[index show new create edit update] do
  member do
    get "movimientos/nuevo", action: :nuevo_movimiento, as: :nuevo_movimiento
    post "movimientos", action: :crear_movimiento, as: :movimientos
    get "movimientos/:movimiento_id/comprobante", action: :comprobante, as: :comprobante
  end
end
