# Frente: reportes. Controladores en el módulo Reportes:: (app/controllers/reportes/), rutas bajo /reportes.
# Reemplace la ruta de relleno por las del frente; conserve el nombre reportes_root (lo usan el menú y EmpresaActiva).
scope "reportes", module: "reportes", as: "reportes" do
  get "/", to: "/en_construccion#show", defaults: { frente: "reportes" }, as: :root
end
