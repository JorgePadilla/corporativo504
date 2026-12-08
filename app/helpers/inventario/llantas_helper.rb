# Medida y condición de los productos (frente llantas): columna de productos y existencias, filtros y tarjeta del POS.
module Inventario::LlantasHelper
  OPCIONES_CONDICION = [ %w[Nueva nueva], %w[Usada usada] ].freeze

  # "205/55R16" con la píldora "Usada" o "Nueva"; "—" si el producto no tiene ninguna.
  def inventario_medida(producto)
    partes = []
    partes << tag.span(producto.medida, class: "cifra font-semibold text-texto") if producto.medida
    partes << inventario_condicion(producto.condicion) if producto.condicion
    partes.empty? ? tag.span("—", class: "text-tenue") : tag.span(safe_join(partes, " "), class: "inline-flex flex-wrap items-center gap-1.5")
  end

  def inventario_condicion(condicion)
    return unless condicion

    tono = condicion.to_s == "usada" ? :aviso : :exito
    render BadgeComponent.new(tono: tono).with_content(condicion.to_s == "usada" ? "Usada" : "Nueva")
  end
end
