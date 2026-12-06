# Frente: inventario. Controladores en el módulo Inventario:: (app/controllers/inventario/), rutas bajo /inventario.
# Reemplace la ruta de relleno por las del frente; conserve el nombre inventario_root (lo usan el menú y EmpresaActiva).
scope "inventario", module: "inventario", as: "inventario" do
  get "/", to: "/en_construccion#show", defaults: { frente: "inventario" }, as: :root
end
