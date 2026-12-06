module NavegacionHelper
  FRENTES_DEL_MENU = %w[pos caja inventario fiscal reportes admin plataforma].freeze

  # Frentes cuyo parcial app/views/navegacion/_<frente>.html.erb se muestra a la membresía activa.
  def frentes_visibles
    politica = policy(:navegacion)
    FRENTES_DEL_MENU.select { |frente| politica.public_send(:"#{frente}?") }
  end

  # Enlace del menú lateral. icono: nombre de un ícono de NavegacionHelper::ICONOS.
  # activo: por defecto, si la ruta actual empieza con la del enlace.
  def enlace_navegacion(texto, ruta, icono: :punto, activo: nil)
    activo = request.path == ruta || (ruta != "/" && request.path.start_with?(ruta)) if activo.nil?
    clases = "flex items-center gap-2.5 rounded-xl px-3 py-2.5 text-sm transition-colors " +
             (activo ? "bg-primario-suave text-primario font-semibold" : "text-tenue hover:bg-fondo hover:text-texto")
    link_to ruta, class: clases, aria: { current: (activo ? "page" : nil) } do
      safe_join([ icono_navegacion(icono), tag.span(texto) ])
    end
  end

  ICONOS = {
    panel: "M3 12l9-9 9 9M5 10v10h14V10",
    caja: "M3 6h18v12H3zM3 10h18M8 15h3",
    cierre: "M9 11l3 3 8-8M20 12v7a2 2 0 01-2 2H6a2 2 0 01-2-2V5a2 2 0 012-2h9",
    inventario: "M21 8l-9-5-9 5 9 5 9-5zM3 8v8l9 5 9-5V8",
    reportes: "M4 20V10M10 20V4M16 20v-7M22 20H2",
    factura: "M6 2h9l5 5v15H6zM14 2v6h6M9 13h6M9 17h6",
    cai: "M12 3l7 3v5c0 4.5-3 8.4-7 10-4-1.6-7-5.5-7-10V6zM9 12l2 2 4-4", # escudo con check: la autorización del SAR
    admin: "M12 15a3 3 0 100-6 3 3 0 000 6zM19.4 15a1.7 1.7 0 00.3 1.8l.1.1a2 2 0 11-2.8 2.8l-.1-.1a1.7 1.7 0 00-1.8-.3 1.7 1.7 0 00-1 1.5V21a2 2 0 11-4 0v-.1a1.7 1.7 0 00-1.1-1.5 1.7 1.7 0 00-1.8.3l-.1.1a2 2 0 11-2.8-2.8l.1-.1a1.7 1.7 0 00.3-1.8 1.7 1.7 0 00-1.5-1H3a2 2 0 110-4h.1a1.7 1.7 0 001.5-1.1 1.7 1.7 0 00-.3-1.8l-.1-.1a2 2 0 112.8-2.8l.1.1a1.7 1.7 0 001.8.3H9a1.7 1.7 0 001-1.5V3a2 2 0 114 0v.1a1.7 1.7 0 001 1.5 1.7 1.7 0 001.8-.3l.1-.1a2 2 0 112.8 2.8l-.1.1a1.7 1.7 0 00-.3 1.8V9a1.7 1.7 0 001.5 1H21a2 2 0 110 4h-.1a1.7 1.7 0 00-1.5 1z",
    plataforma: "M4 4h16v6H4zM4 14h16v6H4zM8 7h.01M8 17h.01",
    punto: "M12 12h.01"
  }.freeze

  def icono_navegacion(nombre)
    tag.svg(width: 20, height: 20, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": 2,
            "stroke-linecap": "round", "stroke-linejoin": "round", "aria-hidden": true) do
      tag.path(d: ICONOS.fetch(nombre.to_sym, ICONOS[:punto]))
    end
  end
end
