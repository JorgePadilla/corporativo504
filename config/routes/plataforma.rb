# Frente: plataforma. Controladores en el módulo Plataforma:: (app/controllers/plataforma/), rutas bajo /plataforma.
# Reemplace la ruta de relleno por las del frente; conserve el nombre plataforma_root (lo usan el menú y EmpresaActiva).
scope "plataforma", module: "plataforma", as: "plataforma" do
  get "/", to: "/en_construccion#show", defaults: { frente: "plataforma" }, as: :root
end
