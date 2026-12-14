# Base de los videos demo de Corporativo 504 (script/video/demo_*.rb): Chrome headless con Capybara, un cuadro por
# Chrome DevTools Protocol con su marca de tiempo real, capa visual inyectada por JS (subtítulo, capítulo, cursor falso,
# resaltado y tarjetas) y ffmpeg al final (H.264 a 30 fps). Cada demo hereda VideoDemo::Grabadora y define:
#   guion         los capítulos, con los ayudantes de abajo (capitulo, decir, resaltar, clic, escribir, entrar, ...)
#   salida        la ruta del MP4
#   titulo_video  la primera línea del .txt de capítulos
#
# Variables: DEMO_URL (http://localhost:3005), VIDEO_TMP (tmp/video), FFMPEG (/opt/homebrew/bin/ffmpeg),
#            SEED_PASSWORD (demo-504-demo), FAST=1 (recorre el guion sin capturar cuadros).
require "bundler/setup"
require "base64"
require "capybara"
require "fileutils"
require "json"
require "selenium-webdriver"

module VideoDemo
  module Constantes
    RAIZ = File.expand_path("../..", __dir__)
    URL = ENV.fetch("DEMO_URL", "http://localhost:3005")
    TMP = File.expand_path(ENV.fetch("VIDEO_TMP", File.join(RAIZ, "tmp/video")))
    FFMPEG = ENV.fetch("FFMPEG", "/opt/homebrew/bin/ffmpeg")
    RAPIDO = ENV["FAST"] == "1"
    CLAVE = ENV.fetch("SEED_PASSWORD", "demo-504-demo")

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
  end

  class Grabadora
    include Constantes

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
      # Lo define cada demo.
      def guion = raise(NotImplementedError)
      def salida = raise(NotImplementedError)
      def titulo_video = "Corporativo 504"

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
        # Con el módulo demo de la tienda, COBRAR pregunta "¿Es una venta demo?": sin marcar la casilla, es venta real.
        clic(@s.find("#pos-demo-imprimir")) if @s.has_css?("#pos-demo-imprimir", visible: true, wait: 1)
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
        FileUtils.mkdir_p(File.dirname(salida))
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
               "-crf", "20", "-pix_fmt", "yuv420p", "-movflags", "+faststart", salida)
      end

      def ffmpeg(*argumentos)
        system(FFMPEG, "-y", "-hide_banner", "-loglevel", "error", *argumentos, exception: true)
      end

      def escribir_capitulos
        lineas = [ titulo_video, "" ]
        @capitulos.each do |titulo, indice|
          cuadro = @cuadros[indice] || @cuadros.last
          lineas << "#{tiempo(cuadro[1])} #{titulo}"
        end
        File.write(salida.sub(/\.mp4\z/, "") + "-capitulos.txt", lineas.join("\n") + "\n")
      end

      def tiempo(segundos)
        total = segundos.floor
        format("%d:%02d", total / 60, total % 60)
      end

      def informe
        puts
        puts RAPIDO ? "Recorrido rápido terminado (sin video)." : "Video: #{salida} (#{@cuadros.size} cuadros, #{tiempo(@cuadros.last&.at(1).to_f)})"
        if @fallos.empty?
          puts "Todos los pasos se grabaron."
        else
          puts "Pasos que fallaron (se saltaron):"
          @fallos.each { |fallo| puts "  - #{fallo}" }
        end
      end
  end
end
