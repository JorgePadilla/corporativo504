# Muestra en la terminal las paletas de color propuestas para la UI.
# Uso: ruby docs/paletas.rb   (necesita una terminal con color de 24 bits: iTerm2, Terminal.app reciente, VS Code, Ghostty)

PALETAS = [
  {
    nombre: "1. Neón Nocturno (oscuro)",
    idea: "Cian eléctrico sobre azul noche. La más 'futurista'; ideal para cajas con pantalla propia.",
    fondo: "#0B1020", superficie: "#141B34", borde: "#26305A", texto: "#E6EAF5", tenue: "#8A94B8",
    primario: "#22D3EE", sobre_primario: "#04131A", acento: "#E879F9",
    exito: "#34D399", aviso: "#FBBF24", error: "#F87171"
  },
  {
    nombre: "2. Aurora (oscuro)",
    idea: "Violeta con acento turquesa, degradado tipo aurora. Elegante, menos 'gamer'.",
    fondo: "#0A0D18", superficie: "#151A2C", borde: "#2A3150", texto: "#ECEBFF", tenue: "#9A98C3",
    primario: "#7C3AED", sobre_primario: "#FFFFFF", acento: "#2DD4BF",
    exito: "#4ADE80", aviso: "#FACC15", error: "#FB7185"
  },
  {
    nombre: "3. Turquesa 504 (oscuro)",
    idea: "Turquesa inspirado en la bandera de Honduras + lima para el dinero. Identidad local.",
    fondo: "#071A1F", superficie: "#0E2830", borde: "#1D4450", texto: "#E3F6F8", tenue: "#86AEB6",
    primario: "#14C8E0", sobre_primario: "#032027", acento: "#A3E635",
    exito: "#A3E635", aviso: "#FCD34D", error: "#FB923C"
  },
  {
    nombre: "4. Vidrio Claro (claro)",
    idea: "Fondo claro con índigo y cian. La más legible bajo luz fuerte de tienda.",
    fondo: "#EEF2F9", superficie: "#FFFFFF", borde: "#D5DCEB", texto: "#0F172A", tenue: "#5B6782",
    primario: "#4F46E5", sobre_primario: "#FFFFFF", acento: "#0891B2",
    exito: "#059669", aviso: "#B45309", error: "#DC2626"
  },
  {
    nombre: "5. Azul 504 actual (referencia)",
    idea: "Lo que tienen hoy los bosquejos (#1A56DB, estilo Flowbite clásico), para comparar.",
    fondo: "#F9FAFB", superficie: "#FFFFFF", borde: "#E5E7EB", texto: "#111827", tenue: "#6B7280",
    primario: "#1A56DB", sobre_primario: "#FFFFFF", acento: "#1E429F",
    exito: "#03543F", aviso: "#723B13", error: "#9B1C1C"
  }
].freeze

RESET = "\e[0m"
ANCHO = 62

def rgb(hex) = hex.delete("#").scan(/../).map { |h| h.to_i(16) }
def fg(hex) = "\e[38;2;#{rgb(hex).join(';')}m"
def bg(hex) = "\e[48;2;#{rgb(hex).join(';')}m"

def luminancia(hex)
  r, g, b = rgb(hex).map do |c|
    c /= 255.0
    c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4
  end
  0.2126 * r + 0.7152 * g + 0.0722 * b
end

def contraste(a, b)
  la, lb = luminancia(a), luminancia(b)
  ((([ la, lb ].max + 0.05) / ([ la, lb ].min + 0.05)) * 10).round / 10.0
end

def nota(ratio) = ratio >= 7 ? "AAA" : ratio >= 4.5 ? "AA" : ratio >= 3 ? "AA grande" : "NO pasa"

# Una línea de la tarjeta: segmentos [texto, color_de_texto, fondo_opcional]
def linea(p, segmentos)
  visibles = segmentos.sum { |t, _| t.gsub(/\e\[[0-9;]*m/, "").length }
  out = bg(p[:superficie]) + fg(p[:borde]) + "  │ "
  segmentos.each do |texto, color, fondo|
    out << bg(fondo || p[:superficie]) << fg(color) << texto
  end
  out << bg(p[:superficie]) << " " * [ ANCHO - 4 - visibles, 0 ].max << fg(p[:borde]) << "│  " << RESET
end

def borde(p, izq, der, titulo = nil)
  medio = titulo ? "─ #{titulo} " : ""
  bg(p[:superficie]) + fg(p[:borde]) + "  #{izq}#{medio}#{'─' * (ANCHO - 3 - medio.length)}#{der}  " + RESET
end

def fondo_vacio(p) = bg(p[:fondo]) + " " * (ANCHO + 3) + RESET

# --html: escribe docs/paletas.html (para ver los colores en el navegador; la
# terminal de Claude Code no muestra colores de 24 bits).
if ARGV.include?("--html")
  def tarjeta_html(p)
    lineas = [ [ "Arroz blanco 5 lb", "2 × L 85.00", "L 170.00", nil ],
              [ "Detergente 1 kg", "1 × L 64.00", "L 64.00", nil ],
              [ "Cerveza lata 355 ml", "6 × L 35.00", "L 210.00", "18%" ] ]
    filas = lineas.map do |n, c, t, tag|
      %(<div class="fila"><span>#{n}#{tag ? %( <b style="color:#{p[:acento]}">#{tag}</b>) : ""}</span><span style="color:#{p[:tenue]}">#{c}</span><span class="num">#{t}</span></div>)
    end.join
    muestras = %i[fondo superficie primario acento exito aviso error texto].map do |k|
      %(<div class="muestra"><i style="background:#{p[k]}"></i><small>#{k}<br><code>#{p[k]}</code></small></div>)
    end.join
    c = ->(a, b) { r = contraste(a, b); "#{r} #{nota(r)}" }
    <<~HTML
      <section style="--fondo:#{p[:fondo]};--sup:#{p[:superficie]};--borde:#{p[:borde]};--texto:#{p[:texto]};--tenue:#{p[:tenue]};--pri:#{p[:primario]};--sobre:#{p[:sobre_primario]};--acento:#{p[:acento]}">
        <h2>#{p[:nombre]}</h2><p class="idea">#{p[:idea]}</p>
        <div class="muestras">#{muestras}</div>
        <div class="escena">
          <div class="caja">
            <header><span>Caja 1 · María López</span><span class="pill" style="color:#{p[:exito]};border-color:#{p[:exito]}">● Abierta</span></header>
            <p class="sub">Factura siguiente 000-001-01-00004127</p>
            #{filas}
            <div class="total"><span>TOTAL</span><strong>L 444.00</strong></div>
            <div class="acciones"><button class="sel">Efectivo</button><button>Tarjeta</button><button class="cobrar">COBRAR</button></div>
            <div class="estados"><span style="color:#{p[:exito]}">✓ Venta lista</span><span style="color:#{p[:aviso]}">⚠ CAI vence en 12 días</span><span style="color:#{p[:error]}">✕ Agotado</span></div>
          </div>
        </div>
        <p class="contraste">Contraste — texto: #{c.(p[:texto], p[:superficie])} · botón: #{c.(p[:sobre_primario], p[:primario])} · tenue: #{c.(p[:tenue], p[:superficie])}</p>
      </section>
    HTML
  end

  html = <<~HTML
    <!DOCTYPE html>
    <html lang="es"><head><meta charset="utf-8"><title>Paletas — Corporativo 504</title>
    <style>
      body{margin:0;font-family:Inter,system-ui,sans-serif;background:#0d0d10;color:#eee;padding:32px}
      h1{font-weight:600;margin:0 0 24px}
      section{background:var(--fondo);color:var(--texto);border-radius:20px;padding:28px;margin-bottom:32px}
      h2{margin:0 0 4px}.idea{color:var(--tenue);margin:0 0 18px}
      .muestras{display:flex;flex-wrap:wrap;gap:14px;margin-bottom:22px}
      .muestra{display:flex;gap:8px;align-items:center}.muestra i{width:44px;height:44px;border-radius:10px;border:1px solid var(--borde)}
      .muestra small{color:var(--tenue);font-size:12px}.muestra code{color:var(--texto)}
      .escena{display:flex;justify-content:center;padding:18px;background:radial-gradient(circle at 30% 0%,color-mix(in srgb,var(--pri) 25%,transparent),transparent 60%)}
      .caja{width:460px;background:var(--sup);border:1px solid var(--borde);border-radius:18px;padding:20px;
            box-shadow:0 0 0 1px color-mix(in srgb,var(--pri) 20%,transparent),0 20px 60px -20px color-mix(in srgb,var(--pri) 45%,transparent);
            animation:entra .5s cubic-bezier(.2,.8,.2,1) both}
      header{display:flex;justify-content:space-between;font-weight:600}
      .pill{border:1px solid;border-radius:99px;padding:2px 10px;font-size:13px}
      .sub{color:var(--tenue);font-size:13px;margin:4px 0 14px}
      .fila{display:grid;grid-template-columns:1fr auto 90px;gap:12px;padding:9px 0;border-bottom:1px solid var(--borde);animation:entra .4s both}
      .fila:nth-of-type(2){animation-delay:.08s}.fila:nth-of-type(3){animation-delay:.16s}
      .num{text-align:right;font-variant-numeric:tabular-nums}
      .total{display:flex;justify-content:space-between;align-items:baseline;margin:16px 0}
      .total span{color:var(--tenue)}.total strong{font-size:34px;color:var(--pri);text-shadow:0 0 24px color-mix(in srgb,var(--pri) 55%,transparent)}
      .acciones{display:flex;gap:8px}.acciones button{font:inherit;padding:10px 14px;border-radius:10px;border:1px solid var(--borde);background:var(--fondo);color:var(--tenue);cursor:pointer}
      .acciones .sel{color:var(--pri);border-color:var(--pri)}
      .acciones .cobrar{margin-left:auto;background:var(--pri);color:var(--sobre);border:0;font-weight:700;padding:10px 26px;transition:transform .12s}
      .acciones .cobrar:hover{transform:translateY(-2px) scale(1.03)}
      .estados{display:flex;gap:16px;margin-top:16px;font-size:13px}
      .contraste{color:var(--tenue);font-size:13px;margin:16px 0 0}
      @keyframes entra{from{opacity:0;transform:translateY(8px)}to{opacity:1;transform:none}}
      @media (prefers-reduced-motion:reduce){*{animation:none!important;transition:none!important}}
    </style></head><body>
    <h1>Paletas propuestas — pantalla de Caja</h1>
    #{PALETAS.map { |p| tarjeta_html(p) }.join("\n")}
    </body></html>
  HTML
  destino = File.join(__dir__, "paletas.html")
  File.write(destino, html)
  puts "Escrito #{destino}"
  exit
end

PALETAS.each do |p|
  puts
  puts "\e[1m#{p[:nombre]}#{RESET}"
  puts "   #{p[:idea]}"
  puts

  # Muestras de color
  %i[fondo superficie primario acento exito aviso error texto].each_slice(4) do |fila|
    puts "   " + fila.map { |k| bg(p[k]) + "        " + RESET + " #{k.to_s.ljust(10)} #{p[k]}  " }.join
  end
  puts

  # Mini pantalla de Caja
  puts fondo_vacio(p)
  puts borde(p, "┌", "┐", "Caja 1 · María López")
  puts linea(p, [ [ "", p[:texto] ], [ " ● Abierta ", p[:exito] ], [ "   Factura 000-001-01-00004127", p[:tenue] ] ])
  puts linea(p, [ [ "", p[:texto] ] ])
  puts linea(p, [ [ "Arroz blanco 5 lb      ", p[:texto] ], [ "2 × L 85.00   ", p[:tenue] ], [ "L 170.00", p[:texto] ] ])
  puts linea(p, [ [ "Detergente 1 kg        ", p[:texto] ], [ "1 × L 64.00    ", p[:tenue] ], [ "L 64.00", p[:texto] ] ])
  puts linea(p, [ [ "Cerveza lata 355 ml    ", p[:texto] ], [ "6 × L 35.00   ", p[:tenue] ], [ "L 210.00", p[:texto] ], [ "  18%", p[:acento] ] ])
  puts linea(p, [ [ "─" * (ANCHO - 6), p[:borde] ] ])
  puts linea(p, [ [ "TOTAL                          ", p[:tenue] ], [ "\e[1mL 444.00\e[22m", p[:primario] ] ])
  puts linea(p, [ [ "", p[:texto] ] ])
  puts linea(p, [ [ " Efectivo ", p[:primario], p[:fondo] ], [ " ", p[:texto] ], [ " Tarjeta ", p[:tenue], p[:fondo] ],
                 [ "          ", p[:texto] ], [ "\e[1m   COBRAR   \e[22m", p[:sobre_primario], p[:primario] ] ])
  puts linea(p, [ [ "", p[:texto] ] ])
  puts linea(p, [ [ "✓ Venta lista  ", p[:exito] ], [ "⚠ CAI vence en 12 días  ", p[:aviso] ], [ "✕ Agotado", p[:error] ] ])
  puts borde(p, "└", "┘")
  puts fondo_vacio(p)

  # Contraste (WCAG): AA = 4.5 para texto normal
  puts "   Contraste:  texto/superficie #{contraste(p[:texto], p[:superficie])} (#{nota(contraste(p[:texto], p[:superficie]))})" \
       "  ·  botón #{contraste(p[:sobre_primario], p[:primario])} (#{nota(contraste(p[:sobre_primario], p[:primario]))})" \
       "  ·  tenue #{contraste(p[:tenue], p[:superficie])} (#{nota(contraste(p[:tenue], p[:superficie]))})"
end
puts
