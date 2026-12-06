# Frente: caja. Controladores en el módulo Cajas:: (app/controllers/cajas/), rutas bajo /caja.
# Reemplace la ruta de relleno por las del frente; conserve el nombre caja_root (lo usan el menú y EmpresaActiva).
scope "caja", module: "cajas", as: "caja" do
  get "/", to: "/en_construccion#show", defaults: { frente: "caja" }, as: :root
end
