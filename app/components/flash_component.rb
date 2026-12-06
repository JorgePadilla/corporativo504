# Mensajes flash (notice / alert). Lo pinta el layout: render FlashComponent.new(flash: flash)
class FlashComponent < ApplicationComponent
  TONOS = {
    "notice" => "bg-exito-suave text-exito border-emerald-200",
    "alert" => "bg-error-suave text-error border-red-200",
    "aviso" => "bg-aviso-suave text-aviso border-amber-300"
  }.freeze

  def initialize(flash:)
    @mensajes = flash.to_hash.slice(*TONOS.keys).select { |_tipo, texto| texto.present? }
  end

  def render? = @mensajes.any?

  def call
    tag.div(class: "flex flex-col gap-2", id: "flash") do
      safe_join(@mensajes.map do |tipo, texto|
        tag.div(texto, class: "animate-entra rounded-xl border px-4 py-3 text-sm font-medium #{TONOS[tipo]}",
                       role: (tipo == "alert" ? "alert" : "status"), id: tipo)
      end)
    end
  end
end
