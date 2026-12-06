# Graba el video demo de Corporativo 504 para una clínica dental: MP4 de 1440x900 con subtítulos de venta en español.
#
#   1. Levante una instancia aparte con su propia base (nunca la de desarrollo):
#        script/video/servidor_demo.sh                  # base limpia + seeds + clínica + servidor en el puerto 3005
#   2. Grabe (con el servidor de arriba corriendo):
#        bundle exec ruby script/video/demo_clinica.rb
#      FAST=1 recorre el guion sin capturar cuadros, para probar el flujo en un par de minutos.
#
# Variables: DEMO_URL (http://localhost:3005), VIDEO_TMP (tmp/video), VIDEO_SALIDA (tmp/video/corporativo504-demo-clinica-dental.mp4),
#            FFMPEG (/opt/homebrew/bin/ffmpeg), SEED_PASSWORD (demo-504-demo).
#
# Cómo graba: Chrome headless con Capybara (sin servidor propio). Cada cuadro se toma con el Chrome DevTools Protocol
# (Page.captureScreenshot) y se guarda con su marca de tiempo real; ffmpeg los une con el demuxer concat (cada cuadro dura
# lo que tardó el siguiente) y saca un H.264 a 30 fps. La capa visual (subtítulo, capítulo, cursor falso, resaltado y
# tarjetas) se inyecta por JS en document.documentElement con estilos por CSSOM: la app no se toca. window.print y
# window.confirm se neutralizan en el navegador para que ningún diálogo bloquee la captura.
# Al final escribe, junto al MP4, un .txt con los capítulos y sus tiempos.
require "bundler/setup"
require "base64"
require "capybara"
require "fileutils"
require "json"
require "selenium-webdriver"

module DemoClinica
  RAIZ = File.expand_path("../..", __dir__)
  URL = ENV.fetch("DEMO_URL", "http://localhost:3005")
  TMP = File.expand_path(ENV.fetch("VIDEO_TMP", File.join(RAIZ, "tmp/video")))
  SALIDA = File.expand_path(ENV.fetch("VIDEO_SALIDA", File.join(TMP, "corporativo504-demo-clinica-dental.mp4")))
  FFMPEG = ENV.fetch("FFMPEG", "/opt/homebrew/bin/ffmpeg")
  RAPIDO = ENV["FAST"] == "1"
  CLAVE = ENV.fetch("SEED_PASSWORD", "demo-504-demo")
  FOTO_PROVEEDOR = File.join(RAIZ, "db/seeds/archivos/factura_proveedor_demo.jpg")

  ANCHO = 1440
  ALTO = 900
  INTERVALO = 0.1 # segundos entre cuadros durante las pausas
  TECLA = 0.085   # segundos por tecla al escribir
  # Vista de teléfono: se captura a 390x844 y se monta sobre una tarjeta de 1440x900 (pantalla en x=880, y=40).
  TELEFONO = { ancho: 390, alto: 844, x: 880, y: 40, w: 378, h: 818 }.freeze
  BILLETES = [ 50_000, 20_000, 10_000, 5_000, 2_000, 1_000, 500, 200, 100, 50, 20, 10, 5, 1 ].freeze

  # Neutraliza los diálogos del navegador (Imprimir y la confirmación del cierre) en cada documento nuevo.
  DIALOGOS_JS = "window.print = function () {}; window.confirm = function () { return true; };".freeze

  # Capa visual. Todo cuelga de #demo-capa (en <html>, fuera del <body> que Turbo reemplaza) y no recibe clics.
  CAPA_JS = <<~JS.freeze
    (() => {
      if (window.__demo) return;
      const Z = "2147483647";
      const FUENTE = '"Inter", ui-sans-serif, system-ui, sans-serif';
      const TITULAR = '"Space Grotesk", "Inter", ui-sans-serif, system-ui, sans-serif';
      const MOVIMIENTO = "left 600ms cubic-bezier(.45,0,.2,1), top 600ms cubic-bezier(.45,0,.2,1)";
      const crear = (id, estilos) => {
        const el = document.createElement("div");
        if (id) el.id = id;
        Object.assign(el.style, estilos);
        return el;
      };
      const d = { objetivo: null, siguiendo: false };

      d.construir = (estado) => {
        const capa = crear("demo-capa", { position: "fixed", inset: "0", pointerEvents: "none", zIndex: Z, fontFamily: FUENTE });
        const marco = crear("demo-marco", { position: "fixed", display: "none", boxSizing: "border-box", border: "4px solid #F59E0B",
          borderRadius: "14px", boxShadow: "0 0 0 5px rgba(245, 158, 11, 0.25), 0 0 30px rgba(245, 158, 11, 0.55)" });
        const barra = crear("demo-barra", { position: "fixed", left: "50%", bottom: "26px", transform: "translateX(-50%)",
          width: "max-content", maxWidth: "1180px", minWidth: "520px", boxSizing: "border-box", padding: "24px 36px 20px",
          background: "rgba(15, 23, 42, 0.87)", color: "#FFFFFF", borderRadius: "18px", display: "none",
          boxShadow: "0 18px 50px rgba(15, 23, 42, 0.45)", backdropFilter: "blur(6px)" });
        const capitulo = crear("demo-capitulo", { position: "absolute", left: "22px", top: "-19px", display: "flex",
          alignItems: "center", gap: "9px", padding: "5px 16px 5px 5px", borderRadius: "999px", color: "#FFFFFF",
          fontFamily: TITULAR, fontSize: "17px", fontWeight: "700", letterSpacing: "0.01em",
          background: "linear-gradient(135deg, #4F46E5, #0E7490)", boxShadow: "0 6px 18px rgba(15, 23, 42, 0.35)" });
        const logo = crear(null, { width: "27px", height: "27px", borderRadius: "9px", background: "#FFFFFF", color: "#4F46E5",
          display: "flex", alignItems: "center", justifyContent: "center", fontSize: "17px", fontWeight: "800" });
        logo.textContent = "5";
        capitulo.append(logo, crear("demo-capitulo-texto", {}));
        const texto = crear("demo-texto", { fontSize: "28px", lineHeight: "1.38", fontWeight: "500", textAlign: "center" });
        barra.append(capitulo, texto);
        const cursor = crear("demo-cursor", { position: "fixed", left: estado.x + "px", top: estado.y + "px", width: "30px",
          height: "30px", marginLeft: "-5px", marginTop: "-3px", filter: "drop-shadow(0 3px 4px rgba(0, 0, 0, 0.35))" });
        cursor.innerHTML = '<svg width="30" height="30" viewBox="0 0 24 24"><path d="M4 2.5 L4 20 L8.6 15.6 L11.6 22 L14.6 20.6 L11.7 14.4 L18 14.4 Z" fill="#111827" stroke="#FFFFFF" stroke-width="1.6" stroke-linejoin="round"/></svg>';
        capa.append(marco, barra, cursor);
        document.documentElement.appendChild(capa);
        cursor.getBoundingClientRect();
        cursor.style.transition = MOVIMIENTO;
        d.seguir();
        return capa;
      };

      // Se llama antes de cada cuadro: rehace la capa si una carga completa la borró y aplica el estado guardado en Ruby.
      d.asegurar = (estado) => {
        const nueva = !document.getElementById("demo-capa");
        if (nueva) d.construir(estado);
        if (document.body && document.body.style.paddingBottom !== estado.relleno) document.body.style.paddingBottom = estado.relleno;
        const barra = document.getElementById("demo-barra");
        const texto = document.getElementById("demo-texto");
        if (texto.textContent !== estado.texto) {
          texto.textContent = estado.texto;
          if (!nueva && estado.texto) barra.animate([{ opacity: 0.55 }, { opacity: 1 }], { duration: 240, easing: "ease-out" });
        }
        document.getElementById("demo-capitulo-texto").textContent = estado.capitulo;
        document.getElementById("demo-capitulo").style.display = estado.capitulo ? "flex" : "none";
        barra.style.display = estado.texto && !estado.telefono ? "block" : "none";
        document.getElementById("demo-cursor").style.display = estado.cursor ? "block" : "none";
      };

      d.mover = (x, y) => {
        const cursor = document.getElementById("demo-cursor");
        if (!cursor) return;
        cursor.style.left = x + "px";
        cursor.style.top = y + "px";
      };

      d.clic = (x, y) => {
        const capa = document.getElementById("demo-capa");
        if (!capa) return;
        const anillo = crear(null, { position: "fixed", left: (x - 24) + "px", top: (y - 24) + "px", width: "48px", height: "48px",
          boxSizing: "border-box", borderRadius: "50%", border: "3px solid #4F46E5", background: "rgba(79, 70, 229, 0.2)" });
        capa.insertBefore(anillo, document.getElementById("demo-cursor"));
        anillo.animate([{ transform: "scale(0.3)", opacity: 1 }, { transform: "scale(1.7)", opacity: 0 }],
          { duration: 650, easing: "ease-out" }).onfinish = () => anillo.remove();
        document.getElementById("demo-cursor").animate([{ transform: "scale(1)" }, { transform: "scale(0.8)" }, { transform: "scale(1)" }],
          { duration: 280 });
      };

      d.resaltar = (el) => { d.objetivo = el || null; d.pintar(); };
      d.pintar = () => {
        const marco = document.getElementById("demo-marco");
        if (!marco) return;
        const el = d.objetivo;
        if (!el || !el.isConnected) { marco.style.display = "none"; return; }
        const r = el.getBoundingClientRect();
        Object.assign(marco.style, { display: "block", left: (r.left - 7) + "px", top: (r.top - 7) + "px",
          width: (r.width + 14) + "px", height: (r.height + 14) + "px" });
      };
      d.seguir = () => {
        if (d.siguiendo) return;
        d.siguiendo = true;
        const paso = () => { d.pintar(); requestAnimationFrame(paso); };
        requestAnimationFrame(paso);
      };

      // Scroll suave y lento, igual en todas las páginas (el de Chrome dura distinto según la distancia).
      d.desplazar = (destino, ms) => {
        const inicio = window.scrollY;
        const maximo = document.documentElement.scrollHeight - window.innerHeight;
        const fin = Math.max(0, Math.min(destino, maximo));
        const t0 = performance.now();
        const paso = (t) => {
          const p = Math.min(1, (t - t0) / ms);
          const e = p < 0.5 ? 2 * p * p : 1 - Math.pow(-2 * p + 2, 2) / 2;
          window.scrollTo(0, inicio + (fin - inicio) * e);
          if (p < 1) requestAnimationFrame(paso);
        };
        requestAnimationFrame(paso);
        return Math.abs(fin - inicio) > 2;
      };

      // Deja el elemento entre la cabecera y la barra del subtítulo (y a la vista si está en una tabla con scroll lateral).
      d.mostrar = (el, alto) => {
        let padre = el.parentElement;
        while (padre && padre !== document.body) {
          const estilo = getComputedStyle(padre);
          if ((estilo.overflowX === "auto" || estilo.overflowX === "scroll") && padre.scrollWidth > padre.clientWidth) {
            const p = padre.getBoundingClientRect();
            const r = el.getBoundingClientRect();
            if (r.right > p.right - 8) padre.scrollTo({ left: padre.scrollLeft + r.right - p.right + 24, behavior: "smooth" });
            else if (r.left < p.left) padre.scrollTo({ left: padre.scrollLeft - (p.left - r.left) - 24, behavior: "smooth" });
            break;
          }
          padre = padre.parentElement;
        }
        const r = el.getBoundingClientRect();
        const arriba = 84;
        const abajo = alto - 200;
        if (r.top >= arriba && r.bottom <= abajo) return false;
        const destino = r.height > abajo - arriba ? window.scrollY + r.top - arriba
                                                  : window.scrollY + r.top - (arriba + (abajo - arriba - r.height) / 2);
        return d.desplazar(destino, 900);
      };

      d.centro = (el) => {
        const r = el.getBoundingClientRect();
        return [Math.round(r.left + Math.min(r.width / 2, 160)), Math.round(r.top + r.height / 2)];
      };

      // Tarjeta a pantalla completa (inicio, final y fondo de la vista de teléfono).
      d.tarjeta = (datos) => {
        const capa = document.getElementById("demo-capa");
        const vieja = document.getElementById("demo-tarjeta");
        if (vieja) vieja.remove();
        if (!datos || !capa) return;
        const izquierda = datos.alinear === "izquierda";
        const t = crear("demo-tarjeta", { position: "fixed", inset: "0", display: "flex", flexDirection: "column",
          alignItems: izquierda ? "flex-start" : "center", justifyContent: "center", gap: "24px",
          padding: izquierda ? "0 0 0 120px" : "0 120px", boxSizing: "border-box", color: "#FFFFFF", fontFamily: TITULAR,
          textAlign: izquierda ? "left" : "center", overflow: "hidden",
          background: "linear-gradient(135deg, #4F46E5 0%, #0E7490 100%)" });
        const brillo = crear(null, { position: "absolute", width: "900px", height: "900px", borderRadius: "50%", right: "-260px",
          top: "-380px", background: "radial-gradient(circle, rgba(255, 255, 255, 0.18), rgba(255, 255, 255, 0) 65%)" });
        const brillo2 = crear(null, { position: "absolute", width: "700px", height: "700px", borderRadius: "50%", left: "-220px",
          bottom: "-360px", background: "radial-gradient(circle, rgba(14, 116, 144, 0.55), rgba(14, 116, 144, 0) 70%)" });
        const logo = crear(null, { width: "124px", height: "124px", borderRadius: "34px", background: "#FFFFFF", color: "#4F46E5",
          display: "flex", alignItems: "center", justifyContent: "center", fontSize: "80px", fontWeight: "700",
          boxShadow: "0 26px 60px rgba(15, 23, 42, 0.35)", position: "relative" });
        logo.textContent = "5";
        const titulo = crear(null, { fontSize: "72px", fontWeight: "700", letterSpacing: "-0.02em", lineHeight: "1.05",
          position: "relative", maxWidth: izquierda ? "640px" : "1100px" });
        titulo.textContent = datos.titulo;
        const sub = crear(null, { fontSize: "34px", fontWeight: "500", lineHeight: "1.3", fontFamily: FUENTE, opacity: "0.96",
          position: "relative", maxWidth: izquierda ? "620px" : "1050px" });
        sub.textContent = datos.subtitulo;
        t.append(brillo, brillo2, logo, titulo, sub);
        if (datos.pie) {
          const pie = crear(null, { fontSize: "23px", fontWeight: "500", fontFamily: FUENTE, opacity: "0.85", marginTop: "14px",
            position: "relative", maxWidth: izquierda ? "620px" : "1100px", lineHeight: "1.5" });
          pie.textContent = datos.pie;
          t.append(pie);
        }
        if (datos.telefono) {
          const caja = crear(null, { position: "absolute", left: (datos.telefono.x - 14) + "px", top: (datos.telefono.y - 12) + "px",
            width: (datos.telefono.w + 28) + "px", height: (datos.telefono.h + 24) + "px", borderRadius: "46px",
            background: "#0B1220", boxShadow: "0 40px 80px rgba(15, 23, 42, 0.5), inset 0 0 0 2px rgba(255, 255, 255, 0.12)" });
          const pantalla = crear(null, { position: "absolute", left: "14px", top: "12px", width: datos.telefono.w + "px",
            height: datos.telefono.h + "px", borderRadius: "10px", background: "#EEF2F9" });
          caja.append(pantalla);
          t.append(caja);
        }
        capa.insertBefore(t, document.getElementById("demo-cursor"));
        if (datos.aparecer) t.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 700, easing: "ease-out" });
      };
      d.quitarTarjeta = () => {
        const t = document.getElementById("demo-tarjeta");
        if (!t) return;
        t.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 800, easing: "ease-in", fill: "forwards" }).onfinish = () => t.remove();
      };

      window.__demo = d;
    })();
  JS

  class Grabadora
    def initialize
      @cuadros = []   # [ ruta, segundos desde el primer cuadro, ¿vista de teléfono? ]
      @capitulos = [] # [ título, índice del primer cuadro ]
      @fallos = []
      @estado = { texto: "", capitulo: "", x: 720, y: 450, cursor: false, telefono: false, relleno: "190px" }
      @numero = 0
      @t0 = nil
      @esperado_centavos = nil
    end

    def grabar
      preparar_carpetas
      abrir_navegador
      guion
    ensure
      cerrar_navegador
      unless RAPIDO || @cuadros.empty?
        armar_video
        escribir_capitulos
      end
      informe
    end

    private
      # ---------------------------------------------------------------- guion
      def guion
        inicio
        capitulo_panel
        capitulo_catalogo
        capitulo_compras
        capitulo_consumo
        capitulo_kardex
        capitulo_caja
        capitulo_movimientos
        capitulo_notas_y_anulaciones
        capitulo_cierre
        capitulo_reportes
        capitulo_administracion
        capitulo_telefono
        final
      end

      def inicio
        paso("tarjeta de inicio") do
          @s.visit "/sesion/new"
          @s.assert_selector(:field, "Correo")
          capitulo(nil, "Presentación")
          tarjeta(titulo: "Corporativo 504",
                  subtitulo: "Punto de venta, inventario y facturación SAR para clínicas dentales",
                  pie: "Recepción · Insumos y recetas · Caja · Facturas con CAI · Reportes")
          esperar(5.5)
          js("window.__demo.quitarTarjeta()")
          esperar(1.0)
        end
      end

      def capitulo_panel
        capitulo(1, "Inicio y panel")
        @estado[:cursor] = true
        paso("login del doctor") do
          decir("Corporativo 504 vive en la nube: entras desde la recepción, tu laptop o tu celular. Sin instalar nada.")
          entrar("doctor@clinica.test")
        end
        paso("panel") do
          resaltar(@s.find("#kpis-panel"), "Al entrar ves el pulso de tu clínica: ventas de hoy, facturas, ticket promedio y faltantes de caja.")
          resaltar(@s.find("#grafica-semana"), "La gráfica de los últimos 7 días te dice cómo va la semana, sin pedirle reportes a nadie.")
          resaltar(@s.find("#avisos-cai"), "Te avisa a tiempo cuando tu CAI está por vencer o se te acaban los números autorizados.")
          resaltar(@s.find("#empresa-activa"), "Con un solo usuario manejas varias empresas o clínicas, cada una con sus datos separados.")
          quitar_resaltado
          enlace = @s.find("nav[aria-label=Principal]").find_link("Panel", exact: true)
          mover(enlace)
          enlace.hover
          resaltar(@s.find("nav[aria-label=Principal]"), "El menú se esconde solo y le deja todo el espacio a tu trabajo. Se abre al pasar el mouse.", 4.0)
          quitar_resaltado
          apartar_puntero
          quitar_resaltado
        end
      end

      def capitulo_catalogo
        capitulo(2, "Catálogo, ISV y recetas")
        paso("catálogo") do
          menu("Inventario")
          @s.assert_selector("h1", text: "Productos")
          decir("Un solo catálogo para todo: productos de higiene que vendes, insumos clínicos y tus servicios.")
          resaltar(fila("#productos", "Limpieza dental (profilaxis)").find("span", text: "Servicio", exact_text: true),
                   "Los servicios llevan su etiqueta: se facturan sin existencias, pero gastan insumos.")
          resaltar(fila("#productos", "Guantes de nitrilo"), "Los insumos, con su costo promedio y su existencia al día.")
        end
        paso("producto y guía del ISV") do
          clic(fila("#productos", "Enjuague bucal 500 ml").find_link("Editar Enjuague bucal 500 ml"))
          @s.assert_selector("h1", text: "Editar producto")
          resaltar(@s.find_field("Impuesto"), "Cada producto con su tarifa de ISV: exento, 15 % o 18 %.")
          resumen = @s.find("summary", text: "¿Cuál le toca?")
          clic(resumen)
          resaltar(resumen.find(:xpath, ".."), "¿Dudas con el impuesto? La guía de la Ley del ISV está ahí mismo, junto al campo.", 4.6)
          quitar_resaltado
        end
        paso("receta de la limpieza") do
          clic_en_menu(@s.find("#menu-inventario").find_link("Productos", exact: true))
          clic(@s.find_link("Receta de Limpieza dental (profilaxis)"))
          @s.assert_selector("h1", text: "Receta de Limpieza dental")
          resaltar(@s.find("#filas-receta"), "La receta de una limpieza: guantes, brocha, pasta profiláctica, mascarilla y eyector.")
          decir("Cada vez que facturas una limpieza, el sistema resta esos insumos de la bodega. Solo.", 4.2)
          resaltar(@s.find("#costo-receta"), "Y sabes cuánto te cuesta cada servicio en insumos, frente a lo que cobras.")
          quitar_resaltado
        end
      end

      def capitulo_compras
        capitulo(3, "Compras con foto")
        paso("login de la asistente") do
          decir("Cada persona entra con su usuario y ve solo lo que le toca. Ahora entra la asistente.", 3.4)
          salir
          entrar("asistente@clinica.test")
        end
        paso("listado de compras") do
          menu("Inventario")
          clic_en_menu(@s.find("#menu-inventario").find_link("Compras", exact: true))
          @s.assert_selector("h1", text: "Compras")
          resaltar(@s.find("#compras tbody tr", match: :first), "La asistente registra las facturas de los proveedores. Aquí están todas, por mes.")
          clic(@s.find("#compras").find_link("Depósito Dental del Norte (demo)"))
          @s.assert_selector("h1", text: "Compra a")
          resaltar(@s.find("#lineas-compra"), "Cada compra con sus productos, cantidades y costos.")
          resaltar(@s.find("#imagen-factura"), "Y con la foto de la factura del proveedor. Se acabaron los papeles perdidos.", 4.4)
          quitar_resaltado
        end
        paso("compra nueva") do
          clic(@s.find_link("+ Registrar otra"))
          @s.assert_selector("h1", text: "Registrar compra")
          decir("Registrar una compra nueva toma un minuto.", 3.0)
          escribir(@s.find_field("Proveedor"), "Dental Central (demo)")
          escribir(@s.find_field("Número de factura del proveedor"), "000-002-01-00018345")
          escoger(@s.find_field("Bodega"), "Bodega de la clínica")
          decir("Le tomas foto a la factura con el celular y la adjuntas.", 3.2)
          adjuntar(@s.find_field("Foto de la factura"), FOTO_PROVEEDOR)
          decir("Una fila por producto, con su cantidad y su costo. El costo promedio se recalcula solo.")
          linea_compra("#linea-1", "Guantes de nitrilo talla M", "5", "248.00")
          linea_compra("#linea-2", "Mascarillas desechables", "8", "97.50")
          linea_compra("#linea-3", "Eyectores de saliva", "4", "121.00")
          clic(@s.find_button("+ Agregar línea"))
          resaltar(@s.all("#lineas-compra .fila-compra").last, "¿La factura trae más productos? Agregas las filas que necesites, o las quitas.", 3.4)
          clic(@s.all("#lineas-compra .fila-compra").last.find_button("Quitar"))
          clic(@s.find_button("Registrar compra"))
          @s.assert_selector("#notice", text: "Compra registrada")
          resaltar(@s.find("#notice"), "Listo: la mercadería entra a la bodega y el kardex queda al día.")
          quitar_resaltado
        end
        paso("existencias actualizadas") do
          clic_en_menu(@s.find("#menu-inventario").find_link("Existencias", exact: true))
          @s.assert_selector("#existencias")
          resaltar(fila("#existencias", "Guantes de nitrilo"), "Las existencias se actualizan al instante: los guantes ya suman las 5 cajas nuevas.")
          quitar_resaltado
        end
      end

      def capitulo_consumo
        capitulo(4, "Consumo interno")
        paso("orden de consumo") do
          clic_en_menu(@s.find("#menu-inventario").find_link("Consumo interno", exact: true))
          @s.assert_selector("h1", text: "Consumo interno")
          decir("Lo que se gasta en el consultorio se registra en una orden de consumo.", 3.2)
          clic(@s.find_link("+ Nueva orden", match: :first))
          @s.assert_selector("h1", text: "Orden de consumo")
          escoger(@s.find_field("Bodega"), "Bodega de la clínica")
          escribir(@s.find_field("Motivo"), "Entrega del mes al consultorio 2")
          decir("Varios insumos en una sola orden: se rebajan todos de una vez.", 3.2)
          linea_consumo(1, "Guantes de nitrilo talla M", "3")
          clic(@s.find_button("+ Agregar línea"))
          linea_consumo(2, "Mascarillas desechables", "2")
          clic(@s.find_button("+ Agregar línea"))
          linea_consumo(3, "Pasta profiláctica", "6")
          clic(@s.find_button("Registrar consumo"))
          @s.assert_selector("#notice", text: "registrada")
          resaltar(@s.find("#aviso"), "Si un insumo queda bajo su mínimo, el sistema te avisa en ese momento.", 4.2)
          resaltar(@s.find("#lineas-orden"), "La orden queda con su número, quién la pidió y el costo de lo consumido.")
          resaltar(@s.find_button("Imprimir"), "Y se imprime para que la firme quien recibe los insumos.", 3.2)
          quitar_resaltado
        end
      end

      def capitulo_kardex
        capitulo(5, "Existencias y kardex")
        paso("bajo mínimo") do
          clic_en_menu(@s.find("#menu-inventario").find_link("Existencias", exact: true))
          @s.assert_selector("#existencias")
          clic(@s.find_field("Solo bajo mínimo", visible: :all))
          @s.assert_selector("#existencias", text: "Pasta profiláctica")
          resaltar(@s.find("#existencias"), "¿Qué hay que pedir? Un clic y ves solo lo que está bajo el mínimo.")
          quitar_resaltado
        end
        paso("kardex de guantes") do
          clic_en_menu(@s.find("#menu-inventario").find_link("Productos", exact: true))
          clic(@s.find_link("Kardex de Guantes de nitrilo talla M (caja de 100)"))
          @s.assert_selector("h1", text: "Kardex")
          decir("El kardex de cada insumo: cada entrada y cada salida, con su saldo.", 3.4)
          resaltar(@s.find("#kardex").find_link("000-002-01-00018345"), "La compra, con enlace a la factura del proveedor.", 3.2)
          resaltar(@s.find("#kardex").find_link("OC-000002"), "El consumo interno, con enlace a su orden.", 3.2)
          receta = @s.all("#kardex tbody tr", text: "Receta de Limpieza").first
          resaltar(receta, "Y lo que gastó la receta de cada servicio facturado, con el número de la factura.", 4.2) if receta
        end
      end

      def capitulo_caja
        capitulo(6, "Caja y facturación")
        paso("login de recepción") do
          decir("En recepción se cobra. La caja ya está abierta con su fondo del día.", 3.2)
          salir
          entrar("recepcion@clinica.test")
          menu("Caja")
          resaltar(@s.find("#cajas"), "La caja de recepción está abierta: turno, fondo y movimientos en un solo lugar.", 3.4)
          clic(@s.find("#cajas").find_link("Ir a vender"))
          @s.assert_selector(:field, "Buscar producto o escanear código")
          @pos_url = @s.current_url
        end
        paso("venta en efectivo") do
          decir("Buscas por nombre o escaneas el código de barras.", 3.0)
          buscar_y_agregar("Limpieza", "Limpieza dental (profilaxis)")
          decir("El paciente se lleva un enjuague: va en la misma factura.", 3.0)
          buscar_y_agregar("Enjuague", "Enjuague bucal 500 ml")
          resaltar(@s.find("#pos-total"), "El total ya trae el ISV incluido.", 3.0)
          escribir(@s.find_field("Efectivo recibido"), "1200")
          resaltar(@s.find("#pos-vuelto"), "Paga en efectivo y el vuelto se calcula solo.", 3.2)
          cobrar
          resaltar(@s.find("#venta-lista-numero"), "Factura emitida con su número correlativo del SAR, en un segundo.")
          ver_factura
          resaltar(@s.find("#autorizacion"), "Sale lista para la impresora térmica de 80 mm, con CAI, rango y fecha límite.", 4.4)
          resaltar(@s.find("#resumen"), "La limpieza va exenta y el enjuague al 15 %: el ISV se separa solo.", 4.4)
          quitar_resaltado
          volver_a_la_caja
        end
        paso("venta con exento y 15 %") do
          decir("Ahora un blanqueamiento con su consulta, pagado con tarjeta.", 3.2)
          buscar_y_agregar("Blanq", "Blanqueamiento dental (estético)")
          buscar_y_agregar("Consulta", "Consulta y diagnóstico")
          clic(@s.find("aside[aria-label='Venta actual'] label", text: "Tarjeta", exact_text: true))
          escribir(@s.find_field("Referencia (voucher o número de transferencia, opcional)"), "58213")
          cobrar
          ver_factura
          resaltar(@s.find("#detalle"), "El blanqueamiento es estético y lleva 15 %; la consulta es un servicio médico exento.", 4.4)
          resaltar(@s.find("#resumen"), "Cada tarifa en su línea: importe exento, gravado e ISV, como lo pide el SAR.", 4.2)
          quitar_resaltado
          volver_a_la_caja
        end
        paso("venta con RTN") do
          decir("¿El cliente pide factura con RTN? Se escribe una vez y sale en la factura.", 3.4)
          escribir(@s.find_field("RTN o identidad"), "0801-9019-004571")
          escribir(@s.find_field("Nombre del cliente"), "Constructora El Roble (demo)")
          buscar_y_agregar("Enjuague", "Enjuague bucal 500 ml", veces: 2)
          buscar_y_agregar("Hilo", "Hilo dental 50 m")
          clic(@s.find("button", text: "Exacto", exact_text: true))
          cobrar
          ver_factura
          resaltar(@s.find("#cliente"), "Con el RTN y el nombre del cliente, listos para su crédito fiscal.", 3.6)
          quitar_resaltado
          volver_a_la_caja
        end
      end

      def capitulo_movimientos
        capitulo(7, "Movimientos de caja")
        paso("salida de efectivo") do
          menu("Caja")
          clic(@s.find("#cajas").find_link("Movimientos"))
          @s.assert_selector("#nuevo-movimiento")
          decir("¿Saliste a comprar agua o café? Las salidas de efectivo se registran con su motivo.", 3.6)
          clic(@s.find("#nuevo-movimiento label", text: "Salida", exact_text: true))
          escribir(@s.find("#nuevo-movimiento").find_field("Monto"), "150.00")
          escribir(@s.find("#nuevo-movimiento").find_field("Motivo"), "Agua y café para la sala de espera")
          clic(@s.find("#nuevo-movimiento").find_button("Registrar"))
          @s.assert_selector("#notice", text: "registrada")
          resaltar(@s.find("#movimientos"), "Cada entrada y salida queda con su hora, su motivo y quién la hizo.")
          quitar_resaltado
        end
      end

      def capitulo_notas_y_anulaciones
        capitulo(8, "Notas de crédito y anulaciones")
        paso("login del doctor") do
          decir("El doctor revisa desde su oficina, o desde su casa.", 3.0)
          salir
          entrar("doctor@clinica.test")
        end
        paso("nota de crédito") do
          menu("Notas de crédito")
          resaltar(@s.find("#facturas-para-nota"), "¿El cliente devuelve algo? Se emite una nota de crédito sobre su factura con RTN.", 4.2)
          clic(@s.find("#facturas-para-nota tbody tr", text: "Constructora El Roble").find_link("Devolver"))
          @s.assert_selector("h1", text: "Nota de crédito")
          escribir(@s.find_field("Devolver Enjuague bucal 500 ml"), "1")
          escribir(@s.find_field("Motivo de la nota de crédito"), "Devolvió un enjuague sellado")
          resaltar(@s.find("#form-nota-credito"), "Devuelves solo lo que regresa, en efectivo o a la tarjeta.", 3.2)
          clic(@s.find_button("Emitir nota de crédito"))
          @s.assert_selector("#notice", text: "Nota de crédito")
          resaltar(@s.find("#notice"), "La nota sale con su propio CAI y el enjuague vuelve al inventario.")
          quitar_resaltado
        end
        paso("anulación") do
          menu("Facturas")
          clic(@s.find_link("000-001-01-00000003"))
          resaltar(@s.find("#items-factura"), "¿Una factura salió con un error? Por ejemplo, este servicio de resina.", 3.4)
          clic(@s.find("#anular-factura"))
          escribir(@s.find_field("Motivo de la anulación"), "Se facturó el servicio equivocado")
          clic(@s.find_button("Anular factura"))
          @s.assert_selector("#estado-factura", text: "Anulada")
          resaltar(@s.find("#estado-factura"), "Anular no borra nada: la factura conserva su número con la leyenda ANULADA.", 4.2)
          quitar_resaltado
          menu("Inventario")
          clic(@s.find_link("Kardex de Resina compuesta A2 (jeringa 4 g)"))
          resaltar(@s.all("#kardex tbody tr").last, "Y los insumos que gastó su receta regresan solos a la bodega.", 4.0)
          quitar_resaltado
        end
        paso("efectivo esperado") do
          menu("Caja")
          clic(@s.find("#cajas").find_link("Movimientos"))
          resumen = @s.find("#resumen-turno")
          resaltar(resumen, "Desde la oficina ves en vivo cuánto efectivo debe haber en la caja.", 3.6)
          @esperado_centavos = centavos(resumen.text[/Efectivo esperado\s*-?L\s*([\d,]+\.\d{2})/, 1])
          quitar_resaltado
        end
      end

      def capitulo_cierre
        capitulo(9, "Cierre de caja")
        paso("conteo de recepción") do
          decir("Al final del día, recepción cierra la caja.", 2.8)
          salir
          entrar("recepcion@clinica.test")
          menu("Caja")
          clic(@s.find("#cajas").find_link("Cerrar caja"))
          @s.assert_selector("#form-cierre")
          decir("Cuenta el efectivo billete por billete, sin ver cuánto debería haber.", 3.4)
          conteo = (@esperado_centavos || 0) - 2_000 # un faltante de L 20.00 para que el doctor lo apruebe
          desglose(conteo).each { |valor, cantidad| escribir(@s.find_field("conteo_#{valor}"), cantidad.to_s, rapido: true) }
          resaltar(@s.find("#efectivo-contado"), "El total contado se suma en vivo.", 3.0)
          escribir(@s.find_field("notas"), "Cierre del turno de la tarde")
          clic(@s.find("#form-cierre").find_button("Cerrar caja"))
          @s.assert_selector("#resultado-cierre")
          resaltar(@s.find("#resultado-cierre"), "Si falta o sobra dinero, queda registrado y el doctor tiene que aprobarlo.", 4.0)
          quitar_resaltado
        end
        paso("aprobación del doctor") do
          salir
          entrar("doctor@clinica.test")
          menu("Caja")
          resaltar(@s.find("#por-aprobar"), "La diferencia le llega al doctor con el nombre de quien cerró.", 3.4)
          clic(@s.find("#por-aprobar").find_button("Aprobar diferencia"))
          @s.assert_selector("#notice", text: "aprobado")
          resaltar(@s.find("#cierres"), "Aprobada, queda en el historial de cierres con quién la aprobó.", 3.6)
          quitar_resaltado
        end
      end

      def capitulo_reportes
        capitulo(10, "Reportes y SAR")
        paso("cierre diario") do
          menu("Reportes")
          @s.assert_selector("h1", text: "Cierre diario")
          resaltar(@s.find("#resumen-cierre"), "El cierre del día: facturas, notas de crédito, neto y anuladas.")
          resaltar(@s.find("#desglose-tarifas"), "Las ventas por tarifa de ISV, listas para tu contador.", 3.4)
          resaltar(@s.find("#turnos"), "Cada turno de caja con su esperado, lo contado y la diferencia.", 3.6)
          resaltar(@s.find_link("Excel"), "Todo se descarga en Excel…", 2.6)
          resaltar(@s.find_link("PDF"), "…o en PDF, con un clic.", 2.6)
          quitar_resaltado
        end
        paso("semanal y mensual") do
          escoger(@s.find_field("Periodo"), "Semanal")
          clic(@s.find_button("Ver reporte"))
          @s.assert_selector("h1", text: "Cierre semanal")
          decir("Cambias a la semana…", 2.6)
          escoger(@s.find_field("Periodo"), "Mensual")
          clic(@s.find_button("Ver reporte"))
          @s.assert_selector("h1", text: "Cierre mensual")
          resaltar(@s.find("#por-dia"), "…o al mes completo, día por día.", 3.2)
          quitar_resaltado
        end
        paso("diferencias por cajero") do
          clic(@s.find("#pestanas-reportes").find_link("Diferencias de caja"))
          @s.assert_selector("h1", text: "Diferencias de caja")
          resaltar(@s.find("#por-cajero"), "Las diferencias de caja por cajero: sabes quién cuadra y quién no.")
          quitar_resaltado
        end
        paso("reportes del SAR") do
          clic(@s.find("#pestanas-reportes").find_link("SAR"))
          resaltar(@s.find("#sar-art53"), "Para el SAR: el archivo mensual de documentos emitidos (Art. 53),", 3.6)
          resaltar(@s.find("#sar-art42"), "el aviso de documentos no usados (Art. 42)…", 3.0)
          resaltar(@s.find("#sar-art38"), "…y el resumen de ventas del mes (Art. 38). Sin armar nada a mano.", 3.6)
          quitar_resaltado
        end
        paso("salud del CAI") do
          menu("CAI")
          resaltar(@s.find("#salud-cai"), "La salud de tu CAI: cuántos números te quedan y cuántos días faltan para la fecha límite.", 4.4)
          quitar_resaltado
        end
      end

      def capitulo_administracion
        capitulo(11, "Administración")
        paso("resumen") do
          menu("Administración")
          resaltar(@s.find("#resumen-admin"), "En Administración controlas usuarios, tiendas, cajas y rangos CAI.", 3.6)
          resaltar(@s.find("#avisos-admin"), "Con avisos de lo que necesita tu atención.", 3.0)
        end
        paso("usuarios") do
          clic(@s.find("#pestanas-admin").find_link("Usuarios"))
          resaltar(@s.find("#membresias"), "Usuarios con roles: administrador, supervisor, cajero y bodeguero.", 3.4)
          clic(@s.find_link("+ Agregar usuario"))
          escribir(@s.find_field("Correo"), "asistente2@clinica.test")
          escribir(@s.find_field("Nombre"), "Asistente 2")
          escoger(@s.find_field("Rol"), "Bodeguero")
          clic(@s.find_button("Guardar usuario"))
          @s.assert_selector("#notice", text: "creado")
          resaltar(@s.find("#notice"), "La persona recibe un correo para crear su propia contraseña. Nadie más la conoce.", 4.2)
          quitar_resaltado
        end
        paso("tiendas, cajas, CAI y emisor") do
          clic(@s.find("#pestanas-admin").find_link("Tiendas"))
          resaltar(@s.find("#tiendas-admin"), "Tus clínicas o sucursales, cada una con su número de establecimiento.", 3.4)
          clic(@s.find("#pestanas-admin").find_link("Cajas"))
          resaltar(@s.find("#cajas-admin"), "Cada caja con su punto de emisión y su bodega.", 3.0)
          clic(@s.find("#pestanas-admin").find_link("Rangos CAI"))
          resaltar(@s.find("#rangos-cai"), "Los rangos CAI de cada caja, con aviso cuando se acercan al límite.", 3.6)
          clic(@s.find("#pestanas-admin").find_link("Emisor"))
          decir("Y los datos del emisor que salen en cada factura, completos según el SAR.", 3.6)
        end
      end

      def capitulo_telefono
        capitulo(12, "En el teléfono")
        paso("vista de teléfono") do
          @estado[:texto] = ""
          @estado[:cursor] = false
          tarjeta(titulo: "También en el teléfono",
                  subtitulo: "Revisa ventas, caja e inventario desde donde estés.",
                  pie: "Funciona en el navegador del celular, la tablet o la computadora.",
                  alinear: "izquierda", telefono: TELEFONO.slice(:x, :y, :w, :h), aparecer: true)
          esperar(2.2)
          guardar_fondo_telefono
          js("window.__demo.tarjeta(null)")
          @estado[:telefono] = true
          vista(TELEFONO[:ancho], TELEFONO[:alto], movil: true)
          @s.visit "/"
          @s.assert_selector("#kpis-panel")
          esperar(1.5)
          desplazar(700, 2.6)
          esperar(1.2)
          desplazar(1400, 2.6)
          esperar(1.2)
          @s.visit "/reportes"
          @s.assert_selector("h1", text: "Cierre diario")
          esperar(1.4)
          desplazar(900, 2.8)
          esperar(1.5)
        ensure
          @estado[:telefono] = false
          vista(ANCHO, ALTO)
        end
      end

      def final
        paso("tarjeta final") do
          @estado[:texto] = ""
          @estado[:cursor] = false
          capitulo(nil, "Pruébalo en tu clínica")
          @estado[:capitulo] = ""
          tarjeta(titulo: "Corporativo 504",
                  subtitulo: "Pruébalo en tu clínica",
                  pie: "Punto de venta · Inventario y recetas · Compras con foto · Facturación SAR · Caja y reportes",
                  aparecer: true)
          esperar(6.5)
        end
      end

      # ---------------------------------------------------------------- acciones con capa visual
      def capitulo(numero, titulo)
        @estado[:capitulo] = numero ? "#{numero} · #{titulo}" : ""
        @capitulos << [ numero ? "#{numero}. #{titulo}" : titulo, @numero ]
      end

      def decir(texto, segundos = nil)
        @estado[:texto] = texto
        esperar((segundos || texto.split.size * 0.28).clamp(3.0, 4.0)) # 3 a 4 s de lectura por subtítulo
      end

      def resaltar(elemento, texto = nil, segundos = nil)
        mostrar(elemento)
        js("window.__demo.resaltar(arguments[0])", elemento)
        texto ? decir(texto, segundos) : esperar(0.6)
      end

      def quitar_resaltado
        js("window.__demo && window.__demo.resaltar(null)")
      end

      def mostrar(elemento)
        movio = @s.evaluate_script("window.__demo.mostrar(arguments[0], arguments[1])", elemento, ALTO)
        esperar(movio ? 1.0 : 0.05)
      end

      def desplazar(destino, segundos)
        js("window.__demo.desplazar(arguments[0], arguments[1])", destino, (segundos * 1000).round)
        esperar(segundos + 0.2)
      end

      def mover(elemento)
        x, y = @s.evaluate_script("window.__demo.centro(arguments[0])", elemento)
        @estado[:x] = x
        @estado[:y] = y
        js("window.__demo.mover(arguments[0], arguments[1])", x, y)
        esperar(0.65)
      end

      # Cursor al elemento, anillo y el clic de verdad.
      def clic(elemento, despues: 0.5)
        quitar_resaltado
        mostrar(elemento)
        mover(elemento)
        js("window.__demo.clic(arguments[0], arguments[1])", @estado[:x], @estado[:y])
        esperar(0.25)
        elemento.click
        esperar(despues)
      end

      # Señala un elemento (cursor y anillo) sin hacer clic: para los <select> nativos, que headless no despliega.
      def senalar(elemento)
        quitar_resaltado
        mostrar(elemento)
        mover(elemento)
        js("window.__demo.clic(arguments[0], arguments[1])", @estado[:x], @estado[:y])
        esperar(0.3)
      end

      def escribir(campo, texto, rapido: false)
        clic(campo, despues: 0.15)
        campo.set("") unless campo.value.to_s.empty?
        if RAPIDO
          campo.send_keys(texto)
        else
          texto.each_char do |caracter|
            inicio = reloj
            campo.send_keys(caracter)
            cuadro
            resto = (rapido ? 0.05 : TECLA) - (reloj - inicio)
            sleep(resto) if resto.positive?
          end
        end
        esperar(0.35)
      end

      def escoger(campo, opcion)
        senalar(campo)
        campo.find(:option, opcion, match: :first).select_option
        esperar(0.7)
      end

      def adjuntar(campo, ruta)
        senalar(campo)
        campo.set(ruta)
        esperar(0.8)
      end

      def menu(texto)
        clic_en_menu(@s.find("nav[aria-label=Principal]").find_link(texto, exact: true, match: :first))
      end

      # El menú lateral se pliega solo (íconos) y se abre al pasar el mouse: el puntero real pasa primero por el enlace
      # para que se vea abierto con sus nombres, y luego el clic. Al navegar se vuelve a plegar.
      def clic_en_menu(enlace)
        quitar_resaltado
        mostrar(enlace)
        mover(enlace)
        enlace.hover
        esperar(0.5)
        js("window.__demo.clic(arguments[0], arguments[1])", @estado[:x], @estado[:y])
        esperar(0.2)
        enlace.click
        esperar(0.5)
      end

      # Saca el puntero real del menú (hacia el contenido) para que se pliegue.
      def apartar_puntero
        @s.find("main").hover
        esperar(0.4)
      end

      def fila(tabla, texto)
        @s.find("#{tabla} tbody tr", text: texto, match: :first)
      end

      def entrar(email)
        @s.assert_selector(:field, "Correo")
        escribir(@s.find_field("Correo"), email)
        escribir(@s.find_field("Contraseña"), CLAVE, rapido: true)
        clic(@s.find_button("Entrar"), despues: 0.3)
        @s.assert_selector("#empresa-activa")
        esperar(0.8)
      end

      def salir
        clic_en_menu(@s.find("nav[aria-label=Principal]").find_button("Salir"))
        @s.assert_selector(:field, "Correo")
        esperar(0.6)
      end

      def linea_compra(fila_id, producto, cantidad, costo)
        fila = @s.find(fila_id)
        escoger(fila.find_field("Producto"), producto)
        escribir(fila.find_field("Cantidad"), cantidad)
        escribir(fila.find_field("Costo unitario (L)"), costo)
      end

      def linea_consumo(numero, producto, cantidad)
        fila = @s.all("#lineas [data-inventario--lineas-target=lista] [data-inventario--lineas-target=fila]")[numero - 1]
        escoger(fila.find_field("Producto"), producto)
        escribir(fila.find_field("Cantidad"), cantidad)
      end

      def buscar_y_agregar(busqueda, producto, veces: 1)
        escribir(@s.find_field("Buscar producto o escanear código"), busqueda)
        tarjeta = @s.find("button[aria-label='Agregar #{producto}']")
        veces.times { clic(tarjeta, despues: 0.5) }
        @s.assert_selector("#pos-lineas [data-linea]", text: producto)
      end

      def cobrar
        clic(@s.find("button", text: /\ACOBRAR/))
        @s.assert_selector("#venta-lista-titulo", text: "Venta lista")
        esperar(0.8)
      end

      # La factura de 80 mm en la misma pestaña (sin el diálogo de impresión), agrandada y centrada para que se lea.
      def ver_factura
        enlace = @s.find_link("Imprimir factura")
        senalar(enlace)
        destino = enlace[:href]
        @s.visit(destino + (destino.include?("?") ? "&" : "?") + "imprimir=0")
        @s.assert_selector("#autorizacion")
        js(<<~JS)
          document.body.style.zoom = "1.6";
          document.body.style.marginLeft = "auto";
          document.body.style.marginRight = "auto";
          document.documentElement.style.background = "linear-gradient(135deg, #E0E7FF, #CFFAFE)";
        JS
        esperar(0.8)
      end

      def volver_a_la_caja
        @s.visit(@pos_url)
        @s.assert_selector(:field, "Buscar producto o escanear código")
        clic(@s.find_button("Nueva venta")) if @s.has_css?("#venta-lista", wait: 1)
        esperar(0.6)
      end

      # ---------------------------------------------------------------- tarjetas y teléfono
      def tarjeta(**datos)
        asegurar_capa # la tarjeta cuelga de la capa: en la primera página todavía no existe
        js("window.__demo.tarjeta(arguments[0])", datos)
      end

      def guardar_fondo_telefono
        return if RAPIDO

        asegurar_capa
        File.binwrite(File.join(TMP, "fondo_telefono.jpg"), Base64.decode64(captura))
      end

      def vista(ancho, alto, movil: false)
        @s.driver.browser.manage.window.resize_to(ancho, alto)
        cdp("Emulation.setDeviceMetricsOverride", width: ancho, height: alto, deviceScaleFactor: 1, mobile: movil)
        cdp("Emulation.setTouchEmulationEnabled", enabled: movil)
      end

      # ---------------------------------------------------------------- cuadros
      def esperar(segundos)
        return sleep([ segundos * 0.04, 0.05 ].min) if RAPIDO

        fin = reloj + segundos
        while reloj < fin
          inicio = reloj
          cuadro
          resto = INTERVALO - (reloj - inicio)
          sleep(resto) if resto.positive?
        end
      end

      def cuadro
        return if RAPIDO

        asegurar_capa
        momento = reloj
        datos = captura
        @t0 ||= momento
        @numero += 1
        ruta = File.join(TMP, "cuadros", format("%06d.jpg", @numero))
        File.binwrite(ruta, Base64.decode64(datos))
        @cuadros << [ ruta, momento - @t0, @estado[:telefono] ]
      rescue Selenium::WebDriver::Error::WebDriverError => error
        warn "  cuadro omitido: #{error.message.lines.first&.strip}"
      end

      def captura
        cdp("Page.captureScreenshot", format: "jpeg", quality: 85)["data"]
      end

      def asegurar_capa
        @s.execute_script("#{CAPA_JS}\nwindow.__demo.asegurar(arguments[0]);", @estado)
      end

      def js(codigo, *argumentos)
        @s.execute_script(codigo, *argumentos)
      end

      def cdp(comando, **parametros)
        @s.driver.browser.execute_cdp(comando, **parametros)
      end

      def reloj
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end

      # Un paso que falla se anota y el guion sigue con el siguiente.
      def paso(nombre)
        puts "· #{nombre}"
        yield
      rescue StandardError => error
        @fallos << "#{nombre}: #{error.class}: #{error.message.lines.first&.strip}"
        warn "  FALLÓ #{nombre}: #{error.class}: #{error.message.lines.first&.strip}"
        begin
          quitar_resaltado
        rescue StandardError
          nil
        end
      end

      def centavos(texto)
        return nil unless texto

        texto.delete(",").sub(".", "").to_i
      end

      def desglose(centavos)
        BILLETES.each_with_object([]) do |valor, partes|
          cantidad, centavos = centavos.divmod(valor)
          partes << [ valor, cantidad ] if cantidad.positive?
        end
      end

      # ---------------------------------------------------------------- navegador, video y capítulos
      def preparar_carpetas
        FileUtils.rm_rf(File.join(TMP, "cuadros"))
        FileUtils.rm_rf(File.join(TMP, "telefono"))
        FileUtils.mkdir_p(File.join(TMP, "cuadros"))
        FileUtils.mkdir_p(File.dirname(SALIDA))
      end

      def abrir_navegador
        Capybara.register_driver(:demo_chrome) do |app|
          opciones = Selenium::WebDriver::Chrome::Options.new
          [ "--headless=new", "--window-size=#{ANCHO},#{ALTO}", "--hide-scrollbars", "--force-device-scale-factor=1",
            "--lang=es-419", "--disable-features=Translate" ].each { |argumento| opciones.add_argument(argumento) }
          opciones.add_preference("intl.accept_languages", "es-HN,es")
          Capybara::Selenium::Driver.new(app, browser: :chrome, options: opciones)
        end
        Capybara.run_server = false
        Capybara.app_host = URL
        Capybara.default_max_wait_time = 10
        Capybara.enable_aria_label = true
        @s = Capybara::Session.new(:demo_chrome)
        cdp("Page.addScriptToEvaluateOnNewDocument", source: "#{DIALOGOS_JS}\n#{CAPA_JS}")
        vista(ANCHO, ALTO)
      end

      def cerrar_navegador
        @s&.driver&.quit
      rescue StandardError
        nil
      end

      # Los cuadros del teléfono (390x844) se montan sobre la tarjeta de fondo para que todo el video sea de 1440x900.
      def componer_telefono
        indices = @cuadros.each_index.select { |i| @cuadros[i][2] }
        fondo = File.join(TMP, "fondo_telefono.jpg")
        return if indices.empty? || !File.exist?(fondo)

        crudos = File.join(TMP, "telefono", "crudos")
        listos = File.join(TMP, "telefono", "listos")
        FileUtils.mkdir_p([ crudos, listos ])
        indices.each_with_index { |i, n| FileUtils.cp(@cuadros[i][0], File.join(crudos, format("%06d.jpg", n + 1))) }
        filtro = "[1:v]scale=#{TELEFONO[:w]}:#{TELEFONO[:h]}[p];[0:v][p]overlay=#{TELEFONO[:x]}:#{TELEFONO[:y]}:shortest=1"
        ffmpeg("-loop", "1", "-i", fondo, "-start_number", "1", "-i", File.join(crudos, "%06d.jpg"),
               "-filter_complex", filtro, "-frames:v", indices.size.to_s, "-q:v", "2", "-start_number", "1",
               File.join(listos, "%06d.jpg"))
        indices.each_with_index do |i, n|
          compuesto = File.join(listos, format("%06d.jpg", n + 1))
          @cuadros[i][0] = compuesto if File.exist?(compuesto)
        end
      end

      def armar_video
        componer_telefono
        lista = File.join(TMP, "cuadros.ffconcat")
        File.open(lista, "w") do |archivo|
          archivo.puts "ffconcat version 1.0"
          @cuadros.each_with_index do |(ruta, segundos, _), i|
            siguiente = @cuadros[i + 1]
            archivo.puts "file '#{ruta}'"
            archivo.puts format("duration %.4f", siguiente ? siguiente[1] - segundos : 0.5)
          end
          archivo.puts "file '#{@cuadros.last[0]}'"
        end
        ffmpeg("-f", "concat", "-safe", "0", "-i", lista, "-vf", "fps=30,scale=in_range=full:out_range=tv,format=yuv420p", "-c:v", "libx264", "-preset", "medium",
               "-crf", "20", "-pix_fmt", "yuv420p", "-movflags", "+faststart", SALIDA)
      end

      def ffmpeg(*argumentos)
        system(FFMPEG, "-y", "-hide_banner", "-loglevel", "error", *argumentos, exception: true)
      end

      def escribir_capitulos
        lineas = [ "Corporativo 504 · Demo para clínicas dentales", "" ]
        @capitulos.each do |titulo, indice|
          cuadro = @cuadros[indice] || @cuadros.last
          lineas << "#{tiempo(cuadro[1])} #{titulo}"
        end
        File.write(SALIDA.sub(/\.mp4\z/, "") + "-capitulos.txt", lineas.join("\n") + "\n")
      end

      def tiempo(segundos)
        total = segundos.floor
        format("%d:%02d", total / 60, total % 60)
      end

      def informe
        puts
        puts RAPIDO ? "Recorrido rápido terminado (sin video)." : "Video: #{SALIDA} (#{@cuadros.size} cuadros, #{tiempo(@cuadros.last&.at(1).to_f)})"
        if @fallos.empty?
          puts "Todos los pasos se grabaron."
        else
          puts "Pasos que fallaron (se saltaron):"
          @fallos.each { |fallo| puts "  - #{fallo}" }
        end
      end
  end
end

DemoClinica::Grabadora.new.grabar if $PROGRAM_NAME == __FILE__
