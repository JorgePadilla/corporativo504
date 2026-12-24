# Frente: reportes. Controladores en el módulo Reportes:: (app/controllers/reportes/), rutas bajo /reportes.
# reportes_root (lo usan el menú y EmpresaActiva) abre el cierre diario.
#
#   reportes_cierre_path(periodo: "semana", fecha: "2026-12-05", format: :xlsx)   # también :pdf
#   reportes_diferencias_path(periodo: "mes", format: :pdf)
#   reportes_administrativo_path(periodo: "mes", categoria: "Granos", format: :xlsx)   # costo, utilidad y margen
#   reportes_sar_root_path                              # SAR (solo admin)
#   reportes_sar_documentos_path(fecha:, format: :txt)  # Art. 53: archivo de texto del mes
#   reportes_sar_no_usados_path(format: :txt)           # Art. 42: aviso de documentos no usados
#   reportes_sar_resumen_path(fecha:, format: :pdf)     # Art. 38: resumen de ventas del mes (también :xlsx)
scope "reportes", module: "reportes", as: "reportes" do
  get "/", to: "cierres#show", as: :root
  get "cierre", to: "cierres#show", as: :cierre
  get "diferencias", to: "diferencias#show", as: :diferencias
  get "administrativo", to: "administrativos#show", as: :administrativo

  scope "sar", module: "sar", as: "sar" do
    get "/", to: "inicio#show", as: :root
    get "documentos", to: "documentos#show", as: :documentos
    get "no-usados", to: "no_usados#show", as: :no_usados
    get "resumen", to: "resumenes#show", as: :resumen
  end
end
