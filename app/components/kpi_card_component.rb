# Tarjeta de indicador del panel y los reportes.
#   render KpiCardComponent.new(titulo: "Ventas de hoy", valor: lempiras(1_234_56), detalle: "32 facturas", tono: :primario)
class KpiCardComponent < ApplicationComponent
  BARRAS = { primario: "bg-primario", acento: "bg-acento", exito: "bg-exito", aviso: "bg-aviso", error: "bg-error",
             neutro: "bg-borde" }.freeze
  # Halo de color en la esquina (clases literales para Tailwind).
  HALOS = { primario: "bg-primario/15", acento: "bg-acento/15", exito: "bg-exito/15", aviso: "bg-aviso/15",
            error: "bg-error/15", neutro: "bg-tenue/10" }.freeze

  def initialize(titulo:, valor:, detalle: nil, tono: :primario)
    @titulo = titulo
    @valor = valor
    @detalle = detalle
    @tono = BARRAS.key?(tono.to_sym) ? tono.to_sym : :primario
  end

  def call
    tag.div(class: "tarjeta tarjeta-viva animate-entra relative overflow-hidden p-5") do
      safe_join([
        tag.span(class: "absolute inset-y-0 left-0 w-1 #{BARRAS[@tono]}", "aria-hidden": true),
        tag.span(class: "pointer-events-none absolute -right-10 -top-10 size-32 rounded-full blur-2xl #{HALOS[@tono]}",
                 "aria-hidden": true),
        tag.p(@titulo, class: "relative text-sm text-tenue"),
        tag.p(@valor, class: "cifra relative mt-1 font-display text-2xl font-bold tracking-tight text-texto"),
        (tag.p(@detalle, class: "relative mt-1 text-xs text-tenue") if @detalle)
      ].compact)
    end
  end
end
