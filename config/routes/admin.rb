# Frente: admin. Controladores en el módulo Admin:: (app/controllers/admin/), rutas bajo /admin.
# Reemplace la ruta de relleno por las del frente; conserve el nombre admin_root (lo usan el menú y EmpresaActiva).
scope "admin", module: "admin", as: "admin" do
  get "/", to: "/en_construccion#show", defaults: { frente: "admin" }, as: :root
end
