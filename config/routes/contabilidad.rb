# Frente: contabilidad (módulo por empresa, docs/DECISIONES.md del 23 de diciembre de 2026). Controladores en
# Contabilidad:: (app/controllers/contabilidad/), rutas bajo /contabilidad. contabilidad_root lo usa el menú.
scope "contabilidad", module: "contabilidad", as: "contabilidad" do
  get "/", to: "panel#show", as: :root
end
