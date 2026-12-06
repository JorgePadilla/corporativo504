# Frente: fiscal. Controladores en el módulo Fiscal:: (app/controllers/fiscal/), rutas bajo /fiscal.
# fiscal_root lo usan el menú y EmpresaActiva. fiscal_imprimir_factura_path es una ruta congelada entre frentes
# (pos redirige ahí después de cobrar): GET /fiscal/facturas/:id/imprimir.
scope "fiscal", module: "fiscal", as: "fiscal" do
  get "/", to: "facturas#index", as: :root

  get "facturas", to: "facturas#index", as: :facturas
  get "facturas/:id", to: "facturas#show", as: :factura
  get "facturas/:id/imprimir", to: "facturas#imprimir", as: :imprimir_factura

  get "facturas/:id/anular", to: "anulaciones#new", as: :anular_factura
  post "facturas/:id/anular", to: "anulaciones#create", as: :anulaciones

  get "notas-credito", to: "notas_credito#index", as: :notas_credito
  get "facturas/:id/nota-credito", to: "notas_credito#new", as: :nueva_nota_credito
  post "facturas/:id/nota-credito", to: "notas_credito#create", as: :crear_nota_credito

  get "cai", to: "cais#index", as: :cai
end
