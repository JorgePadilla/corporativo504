# Píldora de estado.  render BadgeComponent.new(tono: :exito, punto: true).with_content("Caja abierta")
# tono: :neutro | :primario | :acento | :exito | :aviso | :error
# vivo: true (opcional) pone el punto y lo hace latir tres veces al aparecer ("Caja abierta", "En línea").
class BadgeComponent < ApplicationComponent
  # Clases literales (Tailwind solo genera las que ve escritas completas).
  # El texto es pequeño: acento, éxito y error usan un tono más oscuro para cumplir WCAG AA (4.5:1) sobre su fondo suave.
  TONOS = {
    neutro: "bg-fondo text-tenue border-borde",
    primario: "bg-primario-suave text-primario border-indigo-200",
    acento: "bg-acento-suave text-cyan-800 border-cyan-200",
    exito: "bg-exito-suave text-emerald-700 border-emerald-200",
    aviso: "bg-aviso-suave text-aviso border-amber-300",
    error: "bg-error-suave text-red-700 border-red-200"
  }.freeze
  PUNTOS = { neutro: "bg-tenue", primario: "bg-primario", acento: "bg-acento", exito: "bg-exito", aviso: "bg-aviso",
             error: "bg-error" }.freeze

  def initialize(tono: :neutro, punto: false, vivo: false)
    @tono = TONOS.key?(tono.to_sym) ? tono.to_sym : :neutro
    @punto = punto || vivo
    @vivo = vivo
  end

  def call
    tag.span(class: "inline-flex items-center gap-1.5 rounded-full border px-3 py-1 text-xs font-medium #{TONOS[@tono]}") do
      safe_join([ (tag.span(class: [ "size-2 rounded-full", PUNTOS[@tono], ("animate-latido" if @vivo) ].compact.join(" ")) if @punto),
                  content ].compact)
    end
  end
end
