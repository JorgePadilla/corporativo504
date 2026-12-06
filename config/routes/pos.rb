# Frente: pos. Controladores en el módulo Pos:: (app/controllers/pos/), rutas bajo /pos.
# pos_root (escoger caja) lo usan el menú y EmpresaActiva. pos_venta_path(caja) es ruta congelada entre frentes
# (docs/CONTRATOS.md): caja redirige ahí al abrir.
scope "pos", module: "pos", as: "pos" do
  get "/", to: "cajas#index", as: :root
  get "cajas/:caja_id", to: "ventas#show", as: :venta
  get "cajas/:caja_id/productos", to: "productos#index", as: :productos
  post "cajas/:caja_id/cobros", to: "cobros#create", as: :cobros
  get "clientes", to: "clientes#index", as: :clientes
end
