# Rutas de otros frentes que la caja usa por su nombre congelado (docs/CONTRATOS.md) aunque todavía
# no existan en esta rama: Cajas::Rutas.existe?(:pos_venta). Rails 8 carga las rutas de forma diferida,
# así que primero se asegura de que estén cargadas.
module Cajas::Rutas
  module_function

  def existe?(nombre)
    rutas = Rails.application
    rutas.reload_routes_unless_loaded if rutas.respond_to?(:reload_routes_unless_loaded)
    rutas.routes.named_routes.key?(nombre.to_sym)
  end
end
