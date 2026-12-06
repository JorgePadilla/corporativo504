# Frente: fiscal. Controladores en el módulo Fiscal:: (app/controllers/fiscal/), rutas bajo /fiscal.
# Reemplace la ruta de relleno por las del frente; conserve el nombre fiscal_root (lo usan el menú y EmpresaActiva).
scope "fiscal", module: "fiscal", as: "fiscal" do
  get "/", to: "/en_construccion#show", defaults: { frente: "fiscal" }, as: :root
end
