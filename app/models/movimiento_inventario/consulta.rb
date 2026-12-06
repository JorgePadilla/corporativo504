# Frente dueño: inventario (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a MovimientoInventario,
# para no editar app/models/movimiento_inventario.rb (que es de la fundación).
module MovimientoInventario::Consulta
  extend ActiveSupport::Concern

  included do
    scope :cronologico, -> { order(:created_at, :id) }
  end

  def entrada? = cantidad_milesimas.positive?

  # "Compra", "Traslado (salida)"... (config/locales/inventario.es.yml)
  def etiqueta_tipo = I18n.t("inventario.tipos.#{tipo}")
end
