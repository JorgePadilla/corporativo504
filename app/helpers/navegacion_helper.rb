module NavegacionHelper
  FRENTES_DEL_MENU = %w[pos caja inventario fiscal reportes contabilidad admin plataforma].freeze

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
    cotizacion: "M9 3h6v3H9zM7 4.5H5V21h14V4.5h-2M9 11h6M9 15h4",
    recibo: "M6 3h12v18l-2-1.5-2 1.5-2-1.5-2 1.5-2-1.5L6 21zM9 8h6M9 12h6M9 16h3", # tira de recibo dentada
    cierre: "M9 11l3 3 8-8M20 12v7a2 2 0 01-2 2H6a2 2 0 01-2-2V5a2 2 0 012-2h9",
    inventario: "M21 8l-9-5-9 5 9 5 9-5zM3 8v8l9 5 9-5V8",
    reportes: "M21.2 15.9A10 10 0 118 2.8M22 12A10 10 0 0012 2v10z", # pastel
    factura: "M6 2h9l5 5v15H6zM14 2v6h6M9 13h6M9 17h6",
    cai: "M12 3l7 3v5c0 4.5-3 8.4-7 10-4-1.6-7-5.5-7-10V6zM9 12l2 2 4-4", # escudo con check: la autorización del SAR
    nota_credito: "M8.25 9.75h4.875a2.625 2.625 0 010 5.25H12M8.25 9.75L10.5 7.5M8.25 9.75L10.5 12m9-7.243V21.75l-3.75-1.5-3.75 1.5-3.75-1.5-3.75 1.5V4.757c0-1.108.806-2.057 1.907-2.185a48.507 48.507 0 0111.186 0c1.1.128 1.907 1.077 1.907 2.185z", # recibo con reembolso
    sar: "M12 3v17.25m0 0c-1.472 0-2.882.265-4.185.75M12 20.25c1.472 0 2.882.265 4.185.75M18.75 4.97A48.416 48.416 0 0012 4.5c-2.291 0-4.545.16-6.75.47m13.5 0c1.01.143 2.01.317 3 .52m-3-.52l2.62 10.726c.122.499-.106 1.028-.589 1.202a5.988 5.988 0 01-2.031.352 5.988 5.988 0 01-2.031-.352c-.483-.174-.711-.703-.59-1.202L18.75 4.971zm-16.5.52c.99-.203 1.99-.377 3-.52m0 0l2.62 10.726c.122.499-.106 1.028-.589 1.202a5.989 5.989 0 01-2.031.352 5.989 5.989 0 01-2.031-.352c-.483-.174-.711-.703-.59-1.202L5.25 4.971z", # balanza: obligaciones con el SAR
    admin: "M12 15a3 3 0 100-6 3 3 0 000 6zM19.4 15a1.7 1.7 0 00.3 1.8l.1.1a2 2 0 11-2.8 2.8l-.1-.1a1.7 1.7 0 00-1.8-.3 1.7 1.7 0 00-1 1.5V21a2 2 0 11-4 0v-.1a1.7 1.7 0 00-1.1-1.5 1.7 1.7 0 00-1.8.3l-.1.1a2 2 0 11-2.8-2.8l.1-.1a1.7 1.7 0 00.3-1.8 1.7 1.7 0 00-1.5-1H3a2 2 0 110-4h.1a1.7 1.7 0 001.5-1.1 1.7 1.7 0 00-.3-1.8l-.1-.1a2 2 0 112.8-2.8l.1.1a1.7 1.7 0 001.8.3H9a1.7 1.7 0 001-1.5V3a2 2 0 114 0v.1a1.7 1.7 0 001 1.5 1.7 1.7 0 001.8-.3l.1-.1a2 2 0 112.8 2.8l-.1.1a1.7 1.7 0 00-.3 1.8V9a1.7 1.7 0 001.5 1H21a2 2 0 110 4h-.1a1.7 1.7 0 00-1.5 1z",
    plataforma: "M4 4h16v6H4zM4 14h16v6H4zM8 7h.01M8 17h.01",
    contabilidad: "M4 4.5A2.5 2.5 0 016.5 2H20v17H6.5A2.5 2.5 0 004 21.5zM4 21.5A2.5 2.5 0 016.5 19H20M9 7h7M9 11h7", # libro
    # Submenú de inventario.
    productos: "M20.6 13.4l-7.2 7.2a2 2 0 01-2.8 0L3 13V3h10l7.6 7.6a2 2 0 010 2.8zM7.5 7.5h.01",
    existencias: "M4 7l8-4 8 4-8 4zM4 12l8 4 8-4M4 17l8 4 8-4",
    bodegas: "M3 21V9l9-6 9 6v12M7 21v-8h10v8M7 17h10",
    compras: "M3 3h2l2.4 12.2a2 2 0 002 1.8h8.2a2 2 0 002-1.6L21 8H6M9 21h.01M18 21h.01",
    proveedores: "M3 6h11v10H3zM14 9h4l3 3v4h-7M7.5 19a1.5 1.5 0 100-3 1.5 1.5 0 000 3zM17.5 19a1.5 1.5 0 100-3 1.5 1.5 0 000 3z", # camión
    traslados: "M7 7h13l-4-4M17 17H4l4 4",
    ajustes: "M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3M1 14h6M9 8h6M17 16h6",
    consumo: "M9 3h6v3H9zM7 4.5H5V21h14V4.5h-2M9 14h6",
    punto: "M12 12h.01"
  }.freeze

  def icono_navegacion(nombre)
    tag.svg(width: 20, height: 20, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": 2,
            "stroke-linecap": "round", "stroke-linejoin": "round", "aria-hidden": true) do
      tag.path(d: ICONOS.fetch(nombre.to_sym, ICONOS[:punto]))
    end
  end
end
