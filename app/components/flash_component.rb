# Mensajes flash (notice / alert). Lo pinta el layout: render FlashComponent.new(flash: flash)
# Cada mensaje lleva id = tipo (#notice, #alert, #aviso) y role status o alert. El alert entra con una sacudida corta.
class FlashComponent < ApplicationComponent
  # Texto text-sm: éxito y error en un tono más oscuro para cumplir WCAG AA (4.5:1) sobre su fondo suave.
  TONOS = {
    "notice" => "bg-exito-suave text-emerald-700 border-emerald-200",
    "alert" => "bg-error-suave text-red-700 border-red-200",
    "aviso" => "bg-aviso-suave text-aviso border-amber-300"
  }.freeze
  ANIMACIONES = { "notice" => "animate-entra", "alert" => "animate-sacude", "aviso" => "animate-entra" }.freeze
  ICONOS = {
    "notice" => "M20 6L9 17l-5-5",
    "alert" => "M12 8v5M12 16.5h.01M10.3 3.9L1.8 18a2 2 0 001.7 3h17a2 2 0 001.7-3L13.7 3.9a2 2 0 00-3.4 0z",
    "aviso" => "M12 8v5M12 16.5h.01M12 22a10 10 0 100-20 10 10 0 000 20z"
  }.freeze

  def initialize(flash:)
    @mensajes = flash.to_hash.slice(*TONOS.keys).select { |_tipo, texto| texto.present? }
  end

  def render? = @mensajes.any?

  def call
    tag.div(class: "flex flex-col gap-2", id: "flash") do
      safe_join(@mensajes.map do |tipo, texto|
        tag.div(class: "#{ANIMACIONES[tipo]} flex items-start gap-2.5 rounded-xl border px-4 py-3 text-sm font-medium #{TONOS[tipo]}",
                role: (tipo == "alert" ? "alert" : "status"), id: tipo) do
          safe_join([ icono(tipo), tag.span(texto) ])
        end
      end)
    end
  end

  private
    def icono(tipo)
      tag.svg(class: "mt-px size-4 shrink-0", viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": 2.2,
              "stroke-linecap": "round", "stroke-linejoin": "round", "aria-hidden": true) do
        tag.path(d: ICONOS[tipo])
      end
    end
end
