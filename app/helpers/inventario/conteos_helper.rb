# Ayudantes de las vistas de conteos físicos (frente conteos). Nombres con prefijo conteos_ (todos los helpers se
# incluyen en todas las vistas).
module Inventario::ConteosHelper
  TONOS_ESTADO_CONTEO = { "abierto" => :primario, "cerrado" => :aviso, "aplicado" => :exito, "cancelado" => :neutro }.freeze

  def conteos_estado(conteo)
    render BadgeComponent.new(tono: TONOS_ESTADO_CONTEO.fetch(conteo.estado, :neutro), punto: conteo.estado_abierto?)
             .with_content(t("inventario.conteos.estados.#{conteo.estado}"))
  end

  # data-* del formulario de lecturas: el Stimulus inventario--escaner en modo "conteo" manda cada lectura al servidor.
  def conteos_datos_escaner(conteo)
    { controller: "inventario--escaner", "inventario--escaner-modo-value": "conteo",
      "inventario--escaner-url-value": inventario_conteo_lineas_path(conteo) }
  end

  # Diferencia con signo y color: + sobrante (verde), − faltante (rojo), 0 neutro.
  def conteos_diferencia(milesimas, unidad:)
    return tag.span("—", class: "text-tenue") if milesimas.nil?

    texto = (milesimas.positive? ? "+" : "") + Cantidad.formatear(milesimas, unidad: unidad)
    clase = if milesimas.positive? then "font-semibold text-emerald-700"
    elsif milesimas.negative? then "font-semibold text-red-700"
    else "text-tenue"
    end
    tag.span(texto, class: "cifra #{clase}")
  end
end
