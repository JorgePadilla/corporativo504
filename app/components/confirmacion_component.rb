# Confirmación con palomita que se dibuja ("Venta lista", "Caja cerrada", "Contraseña cambiada").
#   render ConfirmacionComponent.new(titulo: "Venta lista", detalle: "Factura 000-001-01-00004127") do |c|
#     c.with_acciones { link_to "Nueva venta", ..., class: "boton-primario" }
#     tag.p(lempiras(total), class: "cifra font-display text-3xl font-bold text-primario")   # contenido opcional
#   end
# tono: :exito (por defecto) | :primario. Animación corta (anillo + trazo); se apaga con "reducir movimiento".
class ConfirmacionComponent < ApplicationComponent
  TONOS = {
    exito: { fondo: "fill-exito-suave", trazo: "stroke-exito" },
    primario: { fondo: "fill-primario-suave", trazo: "stroke-primario" }
  }.freeze

  renders_one :acciones

  def initialize(titulo:, detalle: nil, tono: :exito)
    @titulo = titulo
    @detalle = detalle
    @tono = TONOS.fetch(tono.to_sym, TONOS[:exito])
  end
end
