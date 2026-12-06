# Frente: pos. Controladores en el módulo Pos:: (app/controllers/pos/), rutas bajo /pos.
# Reemplace la ruta de relleno por las del frente; conserve el nombre pos_root (lo usan el menú y EmpresaActiva).
scope "pos", module: "pos", as: "pos" do
  get "/", to: "/en_construccion#show", defaults: { frente: "pos" }, as: :root
end
