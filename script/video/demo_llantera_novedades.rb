# Graba el video de las novedades para la llantera (reunión del 7 de diciembre de 2026): proveedores con código,
# medida y condición, etiquetas con medida, proveedor y costo en clave, conteo físico con la pistola, caja chica,
# ventas por tienda e importación del catálogo desde un CSV. MP4 de 1440x900 con subtítulos en español.
#
#   1. Levante una instancia aparte con su propia base (nunca la de desarrollo):
#        DEMO_SEED=llantera script/video/servidor_demo.sh
#   2. Grabe (con el servidor de arriba corriendo):
#        bundle exec ruby script/video/demo_llantera_novedades.rb
#      FAST=1 recorre el guion sin capturar cuadros.
#
# Variables: las de script/video/grabadora.rb y VIDEO_SALIDA (tmp/video/corporativo504-llantera-novedades.mp4).
# El guion cambia la base (conteo, caja chica, importación): para grabar otra vez, vuelva a levantar el servidor.
require_relative "grabadora"

module DemoLlanteraNovedades
  include VideoDemo::Constantes # RAIZ, TMP, URL, CLAVE, ...

  SALIDA = File.expand_path(ENV.fetch("VIDEO_SALIDA", File.join(TMP, "corporativo504-llantera-novedades.mp4")))
  CSV_DEMO = File.expand_path("llantas_nuevas.csv", __dir__)
  BULEVAR = "Llantera Bulevar del Norte"
  LA_LIMA = "Llantera Salida a La Lima"

  class Grabadora < VideoDemo::Grabadora
    private
      def salida = SALIDA
      def titulo_video = "Corporativo 504 · Novedades para la llantera"

      # ---------------------------------------------------------------- guion
      def guion
        inicio
        capitulo_proveedores
        capitulo_medidas
        capitulo_etiquetas
        capitulo_conteo
        capitulo_aplicar_conteo
        capitulo_caja_chica
        capitulo_ventas_por_tienda
        capitulo_importar
        capitulo_panel
        final
      end

      def inicio
        paso("tarjeta de inicio") do
          @s.visit "/sesion/new"
          @s.assert_selector(:field, "Correo")
          capitulo(nil, "Presentación")
          tarjeta(titulo: "Lo que pidieron",
                  subtitulo: "Novedades de Corporativo 504 para su llantera",
                  pie: "Proveedores · Medida y condición · Etiquetas · Conteo con pistola · Caja chica · Ventas por tienda · Importar catálogo")
          esperar(5.5)
          js("window.__demo.quitarTarjeta()")
          esperar(1.0)
        end
      end

      def capitulo_proveedores
        capitulo(1, "Proveedores con código")
        @estado[:cursor] = true
        paso("login del dueño") do
          decir("Entramos como el dueño. Lo primero que pidieron: saber a quién se le compró cada llanta.", 3.6)
          entrar("dueno@llantera.test")
        end
        paso("lista de proveedores") do
          menu("Inventario")
          clic_en_menu(@s.find("#menu-inventario").find_link("Proveedores", exact: true))
          @s.assert_selector("#proveedores")
          apartar_puntero
          resaltar(@s.find("#proveedores"), "Cada proveedor con un código corto, su RTN, teléfono y contacto.", 3.6)
          resaltar(fila("#proveedores", "PR01"), "Ese código va impreso en la etiqueta de la llanta: así sabe con quién hacer la garantía.", 4.0)
          quitar_resaltado
        end
        paso("últimas compras del producto") do
          clic_en_menu(@s.find("#menu-inventario").find_link("Productos", exact: true))
          @s.assert_selector("#productos")
          clic(@s.find_link("Editar Llanta 205/55R16 Michelin Primacy"))
          @s.assert_selector("#ultimas-compras")
          resaltar(@s.find("#ultimas-compras"), "Y en cada producto: a quién se le compró, cuándo, cuántas y a qué costo.", 4.0)
          quitar_resaltado
        end
      end

      def capitulo_medidas
        capitulo(2, "Medida y condición")
        paso("buscar por medida") do
          clic_en_menu(@s.find("#menu-inventario").find_link("Productos", exact: true))
          @s.assert_selector("#productos")
          decir("Cada llanta tiene su medida y si es nueva o usada.", 3.0)
          escribir(@s.find_field("Medida"), "205/55")
          @s.assert_selector("#productos tbody tr", count: 3)
          resaltar(@s.find("#productos"), "Escribe 205/55 y salen todas las marcas de esa medida, también la usada.", 4.0)
          escoger(@s.find_field("Condición"), "Usada")
          @s.assert_selector("#productos tbody tr", count: 1)
          resaltar(@s.find("#productos"), "O solo las usadas. En la caja la búsqueda funciona igual.", 3.4)
          quitar_resaltado
        end
      end

      def capitulo_etiquetas
        capitulo(3, "Etiquetas con medida y proveedor")
        paso("clave del costo") do
          menu("Administración")
          clic(@s.find("#pestanas-admin").find_link("Etiquetas"))
          @s.assert_selector("#form-etiquetas")
          resaltar(@s.find("#campo-clave-costo"),
                   "Su clave de 10 letras para el costo, como se acostumbra en las llanteras: MURCIELAGO, 1 es M, 2 es U…", 4.0)
          quitar_resaltado
        end
        paso("etiquetas de la compra") do
          menu("Inventario")
          clic_en_menu(@s.find("#menu-inventario").find_link("Compras", exact: true))
          @s.assert_selector("#compras")
          clic(@s.find("#compras").find_link("Distribuidora de Llantas del Norte", match: :first))
          clic(@s.find_link("Imprimir etiquetas"))
          @s.assert_selector("#cantidades-etiquetas")
          resaltar(@s.find("#proveedor-compra"), "Desde la compra, el proveedor sale solo.", 3.0)
          escribir(@s.find_field("Válvula de hule TR413"), "0", rapido: true)
          clic(@s.find("#con-costo"))
          clic(@s.find_button("Actualizar vista previa"))
          @s.assert_selector("#etiquetas .etiqueta__clave")
          etiqueta = @s.find("#etiquetas .etiqueta", match: :first)
          resaltar(etiqueta, "La medida en grande, NUEVA o USADA, el código del proveedor y el costo en clave. El costo nunca va en el QR.", 4.0)
          quitar_resaltado
        end
        paso("tamaño chico para usadas") do
          escoger(@s.find("#tamano-etiqueta"), "50 × 25 mm (2 × 1 pulgadas)")
          clic(@s.find_button("Actualizar vista previa"))
          @s.assert_selector("#etiquetas .etiqueta--50x25")
          resaltar(@s.find("#etiquetas .etiqueta", match: :first),
                   "El tamaño se escoge al imprimir: la chica de 2 × 1 para la impresora pequeña, la de 4 × 2 o 4 × 6 para la grande.", 4.0)
          quitar_resaltado
        end
      end

      def capitulo_conteo
        capitulo(4, "Conteo físico con la pistola")
        paso("abrir conteo") do
          decir("La auditoría semanal: Beto cuenta la bodega de La Lima con la pistola.", 3.4)
          @s.visit("/")
          salir
          entrar("bodega@llantera.test")
          menu("Inventario")
          clic_en_menu(@s.find("#menu-inventario").find_link("Conteos", exact: true))
          @s.assert_selector("h1", text: "Conteos físicos")
          clic(@s.find_link("+ Nuevo conteo", match: :first))
          escoger(@s.find_field("Bodega"), "Bodega La Lima")
          escribir(@s.find_field("Nota (opcional)"), "Conteo semanal", rapido: true)
          clic(@s.find_button("Abrir conteo"))
          @s.assert_selector("#escaner")
        end
        paso("escanear") do
          resaltar(@s.find("#escaner"), "Cada lectura de la pistola suma una y se guarda al instante, aunque se caiga la tableta.", 4.0)
          3.times { escanear("LL2457016KU") }
          resaltar(@s.find("#lineas-conteo"), "Tres lecturas, tres llantas. Varios pueden contar el mismo conteo a la vez.", 3.6)
          decir("¿Una estiba de 10? Escribe la cantidad y escanea una vez.", 3.0)
          escanear("LL1956515WL", cantidad: "10")
          escanear("LL2156016FS", cantidad: "6")
          escanear("LL2357016BS", cantidad: "4")
          3.times { escanear("LL2457016KU") }
          resaltar(@s.find("#lineas-conteo"), "Cuatro medidas contadas. Si alguien se equivoca, corrige la cantidad aquí mismo.", 3.6)
          quitar_resaltado
        end
        paso("cerrar") do
          clic(@s.find_button("Cerrar conteo"))
          @s.assert_selector("#resumen-conteo")
          resaltar(@s.find("#resumen-conteo"), "Al cerrar: sobrantes y faltantes, valorados al costo.", 3.4)
          resaltar(@s.find("#diferencias-conteo"), "Falta una llanta 235/70R16. Lo que no se escaneó cuenta como cero.", 4.0)
          resaltar(@s.find("#pendiente-aplicar"), "El inventario todavía no cambia: lo revisa y lo aplica el dueño.", 3.4)
          quitar_resaltado
        end
      end

      def capitulo_aplicar_conteo
        capitulo(5, "El dueño aplica el conteo")
        paso("aplicar") do
          @conteo_url = @s.current_url
          salir
          entrar("dueno@llantera.test")
          @s.visit(@conteo_url)
          @s.assert_selector("#diferencias-conteo")
          resaltar(@s.find("#exportar-xlsx"), "Puede bajar las diferencias en Excel o PDF.", 3.0)
          clic(@s.find_button("Aplicar ajustes"))
          @s.assert_selector("#notice")
          resaltar(@s.find("#notice"), "Aplicado: cada diferencia queda en el kardex como ajuste, con el número del conteo.", 4.0)
          quitar_resaltado
        end
      end

      def capitulo_caja_chica
        capitulo(6, "Caja chica")
        paso("ver la caja chica") do
          menu("Caja")
          clic_en_menu(@s.find("nav[aria-label=Principal]").find_link("Caja chica", exact: true))
          @s.assert_selector("#cajas-chicas")
          clic(@s.find("#cajas-chicas").find_link("Ver movimientos", match: :first))
          @s.assert_selector("#resumen-caja-chica")
          resaltar(@s.find("#resumen-caja-chica"), "Un fondo aparte en cada tienda, separado del efectivo de las ventas.", 3.6)
          quitar_resaltado
        end
        paso("registrar gasto") do
          clic(@s.find("#accion-gasto"))
          @s.assert_selector("#form-movimiento-caja-chica")
          escribir(@s.find_field("Monto (L)"), "120")
          escoger(@s.find_field("Categoría"), "Mensajería")
          escribir(@s.find_field("Descripción"), "Envío de llantas a cliente en Choloma", rapido: true)
          resaltar(@s.find_field("Comprobante (foto o PDF, opcional)"), "Y si quiere, la foto del recibo.", 2.8)
          clic(@s.find_button("Registrar"))
          @s.assert_selector("#movimientos-caja-chica", text: "Choloma")
          resaltar(@s.find("#movimientos-caja-chica"), "Cada gasto con su categoría, quién lo hizo y el saldo que queda.", 3.6)
          quitar_resaltado
        end
        paso("reponer desde la caja de ventas") do
          clic(@s.find("#accion-reposicion"))
          @s.assert_selector("#form-movimiento-caja-chica")
          decir("Cuando se acaba, se repone. Si el efectivo sale de la caja de ventas…", 3.2)
          escoger(@s.find_field("¿De dónde sale el efectivo?"), "Mostrador · Carla Caja")
          resaltar(@s.find("#ayuda-origen"), "…queda también como salida en el turno, para que el arqueo de ventas cuadre.", 4.0)
          escribir(@s.find_field("Monto (L)"), "347.50")
          clic(@s.find_button("Registrar"))
          @s.assert_selector("#kpi-saldo", text: "1,000.00")
          resaltar(@s.find("#resumen-periodo"), "De vuelta en L 1,000, y el reporte del periodo dice en qué se gastó.", 3.6)
          quitar_resaltado
        end
      end

      def capitulo_ventas_por_tienda
        capitulo(7, "Ventas de todas las tiendas")
        paso("reporte") do
          menu("Reportes")
          @s.assert_selector("#filtros-reporte")
          resaltar(@s.find("#filtro-tiendas"), "Escoge una tienda, varias o todas.", 3.0)
          quitar_resaltado
          @s.assert_selector("#ventas-por-tienda")
          resaltar(@s.find("#ventas-por-tienda"), "Cada tienda por día y el total consolidado, sin pedirle cuentas a nadie. También en Excel y PDF.", 4.0)
          @s.has_css?("#turnos") && resaltar(@s.find("#turnos"), "Y los turnos de caja de cada tienda, con su cajero.", 3.2)
          quitar_resaltado
        end
      end

      def capitulo_importar
        capitulo(8, "Cargar el catálogo desde Excel")
        paso("importar") do
          menu("Inventario")
          clic_en_menu(@s.find("#menu-inventario").find_link("Productos", exact: true))
          clic(@s.find_link("Importar CSV"))
          @s.assert_selector("#form-importacion")
          decir("Para empezar no hay que capturar llanta por llanta: se llena la plantilla en Excel y se guarda como CSV.", 4.0)
          adjuntar(@s.find_field("Archivo CSV"), CSV_DEMO)
          escoger(@s.find_field("Bodega para la existencia inicial"), "Bodega de llantas")
          clic(@s.find_button("Ver vista previa"))
          @s.assert_selector("#filas-importacion")
          resaltar(@s.find("#resumen-importacion"), "Primero una vista previa: qué se crea, qué se actualiza y qué fila trae errores.", 4.0)
          clic(@s.find_button("Confirmar importación"))
          @s.assert_selector("#resultado-importacion")
          resaltar(@s.find("#resultado-importacion"), "Listo: seis llantas nuevas con su existencia inicial en el kardex.", 3.6)
          quitar_resaltado
        end
      end

      def capitulo_panel
        capitulo(9, "Todo en el panel")
        paso("panel") do
          menu("Panel")
          @s.assert_selector("#kpis-panel")
          if @s.has_css?("#conteos-panel", wait: 2)
            resaltar(@s.find("#conteos-panel"), "El último conteo de cada bodega, y un aviso si pasa una semana sin contar.", 4.0)
          end
          resaltar(@s.find("#kpis-panel"), "Y las ventas del día de todas las tiendas, desde el celular si quiere.", 3.4)
          quitar_resaltado
        end
      end

      def final
        paso("tarjeta final") do
          @estado[:texto] = ""
          @estado[:cursor] = false
          capitulo(nil, "Pruébenlo este fin de semana")
          @estado[:capitulo] = ""
          tarjeta(titulo: "Corporativo 504",
                  subtitulo: "Listo para probar el 12 y 13 de diciembre",
                  pie: "Proveedores · Etiquetas QR · Conteo con pistola · Caja chica · Ventas por tienda · Facturación SAR",
                  aparecer: true)
          esperar(6.5)
        end
      end

      # ---------------------------------------------------------------- la pistola
      # Teclea el código rápido y manda Enter, como una pistola USB. Con cantidad, la escribe antes (pantalla de conteo).
      def escanear(codigo, cantidad: nil)
        escribir(@s.find_field("Cantidad (opcional)"), cantidad, rapido: true) if cantidad
        campo = @s.find_field("Escanear")
        escribir(campo, codigo, rapido: true)
        campo.send_keys(:enter)
        @s.assert_selector(:field, "Escanear", with: "")
        esperar(0.8)
      end
  end
end

DemoLlanteraNovedades::Grabadora.new.grabar if $PROGRAM_NAME == __FILE__
