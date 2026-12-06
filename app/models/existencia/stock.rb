# Frente dueño: inventario (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Existencia,
# para no editar app/models/existencia.rb (que es de la fundación).
module Existencia::Stock
  extend ActiveSupport::Concern

  # Estado de una cantidad frente al stock mínimo del producto (misma regla que Existencia#bajo_minimo?):
  #   :agotado (<= 0), :bajo_minimo (<= mínimo), :disponible.
  def self.estado(cantidad_milesimas, minimo_milesimas)
    cantidad = cantidad_milesimas.to_i
    if cantidad <= 0 then :agotado
    elsif cantidad <= minimo_milesimas.to_i then :bajo_minimo
    else :disponible
    end
  end

  def estado = Existencia::Stock.estado(cantidad_milesimas, producto.stock_minimo_milesimas)
end
