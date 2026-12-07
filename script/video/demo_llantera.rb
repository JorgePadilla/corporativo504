# Graba el video demo de Corporativo 504 para una llantera: etiquetas QR por modelo de llanta, compras y salidas
# escaneando, venta con montaje y balanceo, existencias y kardex. MP4 de 1440x900 con subtítulos en español.
#
#   1. Levante una instancia aparte con su propia base (nunca la de desarrollo):
#        DEMO_SEED=llantera script/video/servidor_demo.sh   # base limpia + seeds + llantera + servidor en el puerto 3005
#   2. Grabe (con el servidor de arriba corriendo):
#        bundle exec ruby script/video/demo_llantera.rb
#      FAST=1 recorre el guion sin capturar cuadros.
#
# Variables: las de script/video/grabadora.rb y VIDEO_SALIDA (tmp/video/corporativo504-demo-llantera.mp4).
# La pistola se simula tecleando el código de la etiqueta y Enter, que es lo que hace una pistola USB.
require_relative "grabadora"

module DemoLlantera
  include VideoDemo::Constantes # RAIZ, TMP, URL, CLAVE, ...

  SALIDA = File.expand_path(ENV.fetch("VIDEO_SALIDA", File.join(TMP, "corporativo504-demo-llantera.mp4")))

  class Grabadora < VideoDemo::Grabadora
    private
      def salida = SALIDA
      def titulo_video = "Corporativo 504 · Demo para llanteras"

      # ---------------------------------------------------------------- guion
      def guion
        inicio
        capitulo_panel
        capitulo_catalogo
        capitulo_configurar_etiquetas
        capitulo_imprimir_etiquetas
        capitulo_compra_escaneando
        capitulo_venta
        capitulo_salida
        capitulo_existencias
        capitulo_dueno
        final
      end

      def inicio
        paso("tarjeta de inicio") do
          @s.visit "/sesion/new"
          @s.assert_selector(:field, "Correo")
          capitulo(nil, "Presentación")
          tarjeta(titulo: "Corporativo 504",
                  subtitulo: "Punto de venta, inventario con etiquetas QR y facturación SAR para llanteras",
                  pie: "Etiquetas por llanta · Entradas y salidas escaneando · Montaje y balanceo · Facturas con CAI")
          esperar(5.5)
          js("window.__demo.quitarTarjeta()")
          esperar(1.0)
        end
      end

      def capitulo_panel
        capitulo(1, "Inicio y panel")
        @estado[:cursor] = true
        paso("login del dueño") do
          decir("Corporativo 504 vive en la nube: entras desde el mostrador, la bodega o tu celular. Sin instalar nada.")
          entrar("dueno@llantera.test")
        end
        paso("panel") do
          resaltar(@s.find("#kpis-panel"), "Al entrar ves cómo va el día: ventas, facturas, ticket promedio y faltantes de caja.")
          resaltar(@s.find("#grafica-semana"), "Y la semana completa, sin pedirle reportes a nadie.", 3.0)
          quitar_resaltado
        end
      end

      def capitulo_catalogo
        capitulo(2, "Catálogo de llantas")
        paso("catálogo") do
          menu("Inventario")
          @s.assert_selector("h1", text: "Productos")
          decir("Cada medida y marca es un producto: llantas de carro, de camioneta y de moto, accesorios y servicios.", 4.0)
          resaltar(fila("#productos", "Llanta 205/55R16 Michelin Primacy"),
                   "Con su código, su precio con ISV, su costo promedio y cuántas te quedan.", 3.6)
          resaltar(@s.find_link("Etiquetas de Llanta 205/55R16 Michelin Primacy"),
                   "Y desde aquí imprimes sus etiquetas.", 3.0)
          quitar_resaltado
        end
      end

      def capitulo_configurar_etiquetas
        capitulo(3, "Configurar las etiquetas")
        paso("formato y tamaño") do
          menu("Administración")
          clic(@s.find("#pestanas-admin").find_link("Etiquetas"))
          @s.assert_selector("#form-etiquetas")
          decir("Una sola vez escoges cómo salen tus etiquetas.", 3.0)
          resaltar(@s.find("#form-etiquetas fieldset", text: "Formato"),
                   "QR: lo lee una pistola 2D aunque la llanta esté sucia o la etiqueta rayada.", 4.0)
          resaltar(@s.find("#form-etiquetas fieldset", text: "Tamaño de la etiqueta"),
                   "De 10 × 5 cm para llantas: se lee de lejos, en la estiba o en el rack.", 3.6)
          resaltar(@s.find("#vista-previa-etiqueta"), "Así se ve: el QR, el nombre, el código y el precio.", 3.4)
        end
        paso("Code 128 para pistolas viejas") do
          decir("¿Tienes pistolas viejas que solo leen barras? Escoges Code 128 y listo.", 3.4)
          clic(@s.find("#form-etiquetas label", text: "Code 128"))
          clic(@s.find_button("Guardar"))
          @s.assert_selector("#vista-previa-etiqueta .etiqueta--code128")
          resaltar(@s.find("#vista-previa-etiqueta"), "El mismo código, ahora en barras.", 3.0)
          clic(@s.find("#form-etiquetas label", text: /\AQR/))
          clic(@s.find_button("Guardar"))
          @s.assert_selector("#vista-previa-etiqueta .etiqueta--qr")
          quitar_resaltado
        end
      end

      def capitulo_imprimir_etiquetas
        capitulo(4, "Imprimir etiquetas")
        paso("etiquetas de un modelo") do
          menu("Inventario")
          clic(@s.find_link("Etiquetas de Llanta 205/55R16 Michelin Primacy"))
          @s.assert_selector("#etiquetas .etiqueta")
          decir("¿Llegaron 8 llantas? Pides 8 etiquetas, una para cada llanta.", 3.4)
          escribir(@s.find_field("Cantidad"), "8")
          clic(@s.find_button("Actualizar vista previa"))
          @s.assert_selector("#etiquetas .etiqueta", count: 8)
          resaltar(@s.find("#etiquetas"), "Todas iguales: la etiqueta es del modelo, no de cada llanta.", 3.4)
          senalar(@s.find_button("Imprimir 8 etiquetas"))
          decir("Salen en la impresora térmica de etiquetas, una por una, listas para pegar en el costado de la llanta.", 4.0)
          quitar_resaltado
        end
        paso("etiquetas de una compra") do
          @s.visit("/inventario/compras")
          @s.assert_selector("#compras")
          clic(@s.find("#compras").find_link("Distribuidora de Llantas del Norte (demo)", match: :first))
          clic(@s.find_link("Imprimir etiquetas"))
          @s.assert_selector("#cantidades-etiquetas")
          decir("O todas las de una compra de un solo: una etiqueta por cada llanta que entró.", 3.4)
          resaltar(@s.find("#cantidades-etiquetas"), "Las cantidades salen de la factura del distribuidor. Si ya tenías etiquetas, las cambias.", 4.0)
          escribir(@s.find_field("Válvula de hule TR413"), "0", rapido: true)
          clic(@s.find_button("Actualizar vista previa"))
          @s.assert_selector("#boton-imprimir", text: "Imprimir 20 etiquetas")
          resaltar(@s.find("#boton-imprimir"), "Las válvulas no llevan etiqueta: con 0 no se imprimen. Quedan 20, una por llanta.", 3.8)
          resaltar(@s.find("#aviso-codigos", wait: 1), "Si un código trae signos que la pistola puede leer mal, te avisa.", 3.2) if @s.has_css?("#aviso-codigos", wait: 0)
          quitar_resaltado
          clic(@s.find_link("← Volver a la compra"))
        end
      end

      def capitulo_compra_escaneando
        capitulo(5, "Recibir mercadería escaneando")
        paso("login de bodega") do
          decir("En la bodega, Beto recibe el pedido nuevo.", 2.8)
          salir
          entrar("bodega@llantera.test")
          menu("Inventario")
          clic_en_menu(@s.find("#menu-inventario").find_link("Compras", exact: true))
          clic(@s.find_link("+ Registrar compra", match: :first))
          @s.assert_selector("h1", text: "Registrar compra")
        end
        paso("escanear llantas") do
          escribir(@s.find_field("Proveedor"), "Distribuidora de Llantas del Norte (demo)", rapido: true)
          escribir(@s.find_field("Número de factura del proveedor"), "000-001-01-00012931", rapido: true)
          resaltar(@s.find("#escaner"), "Ahora solo apunta la pistola a cada llanta. Cada lectura suma una.", 3.6)
          4.times { escanear("LL2055516HK") }
          resaltar(@s.find("#linea-1"), "Cuatro lecturas, una sola línea con 4 llantas y el costo promedio ya puesto.", 4.0)
          3.times { escanear("LL2657016GY") }
          escanear("ACVALVULA")
          resaltar(@s.find("#lineas-compra"), "Otra medida, otra línea. Cambias el costo si la factura trae otro precio.", 3.8)
          escribir(@s.find("#linea-1").find_field("Costo unitario (L)"), "1640.00")
          quitar_resaltado
        end
        paso("código desconocido") do
          escanear("LL2755520XX")
          resaltar(@s.find("#mensaje-escaner"), "¿Una llanta que todavía no está en el catálogo? Te avisa y la creas con ese código.", 4.0)
          quitar_resaltado
        end
        paso("registrar compra") do
          clic(@s.find_button("Registrar compra"))
          @s.assert_selector("#notice", text: "Compra registrada")
          resaltar(@s.find("#notice"), "Listo: el inventario subió y el costo promedio se recalculó solo.", 3.4)
          resaltar(@s.find_link("Imprimir etiquetas"), "Y ya puedes imprimir las etiquetas de lo que acaba de entrar.", 3.2)
          quitar_resaltado
        end
      end

      def capitulo_venta
        capitulo(6, "Vender escaneando")
        paso("login del mostrador") do
          decir("En el mostrador, Carla vende y factura.", 2.8)
          salir
          entrar("mostrador@llantera.test")
          menu("Caja")
          clic(@s.find("#cajas").find_link("Ir a vender"))
          @s.assert_selector(:field, "Buscar producto o escanear código")
          @pos_url = @s.current_url
        end
        paso("venta con montaje") do
          decir("El cliente lleva dos llantas: escaneas la etiqueta de cada una.", 3.2)
          2.times { escanear_en_caja("LL1956515WL", "Llanta 195/65R15 Westlake RP18") }
          decir("Y le cobras el montaje y balanceo de cada llanta.", 3.0)
          buscar_y_agregar("Montaje", "Montaje y balanceo (por llanta)", veces: 2)
          resaltar(@s.find("#pos-total"), "El total ya trae el ISV incluido.", 3.0)
          escribir(@s.find_field("Efectivo recibido"), "4000")
          cobrar
          resaltar(@s.find("#venta-lista-numero"), "Factura emitida con su correlativo del SAR, en un segundo.", 3.2)
          ver_factura
          resaltar(@s.find("#detalle"), "Llantas y servicio en la misma factura, con CAI, rango y fecha límite.", 4.0)
          quitar_resaltado
          volver_a_la_caja
          decir("Las llantas salieron del inventario, y el montaje gastó sus válvulas y pesas: lo verás en el kardex.", 4.0)
        end
      end

      def capitulo_salida
        capitulo(7, "Sacar sin vender")
        paso("ajuste por garantía") do
          decir("¿Una llanta con daño de fábrica que regresa al distribuidor? Se saca escaneando.", 3.4)
          salir
          entrar("bodega@llantera.test")
          menu("Inventario")
          clic_en_menu(@s.find("#menu-inventario").find_link("Ajustes", exact: true))
          @s.assert_selector("h1", text: "Ajuste de inventario")
          escanear("LL2055516MI")
          resaltar(@s.find_field("Producto"), "La pistola escoge la llanta.", 2.8)
          escoger(@s.find_field("Bodega"), "Bodega de llantas · Llantera Bulevar del Norte")
          clic(@s.find("label", text: "Restar (merma, daño, faltante)"))
          escribir(@s.find_field("Motivo"), "Daño de fábrica: garantía con el distribuidor", rapido: true)
          clic(@s.find_button("Registrar ajuste"))
          @s.assert_selector("#notice", text: "Ajuste registrado")
          resaltar(@s.find("#notice"), "Queda en el kardex con el motivo y quién la sacó.", 3.2)
          quitar_resaltado
        end
      end

      def capitulo_existencias
        capitulo(8, "Existencias y kardex")
        paso("bajo mínimo") do
          clic_en_menu(@s.find("#menu-inventario").find_link("Existencias", exact: true))
          @s.assert_selector("#existencias")
          clic(@s.find_field("Solo bajo mínimo", visible: :all))
          @s.assert_selector("#existencias", text: "Llanta")
          resaltar(@s.find("#existencias"), "¿Qué medidas hay que pedir? Un clic y ves solo lo que está bajo el mínimo.", 3.6)
          quitar_resaltado
        end
        paso("kardex de válvulas") do
          clic_en_menu(@s.find("#menu-inventario").find_link("Productos", exact: true))
          clic(@s.find_link("Kardex de Válvula de hule TR413"))
          @s.assert_selector("h1", text: "Kardex")
          decir("El kardex de las válvulas: entradas, salidas y saldo.", 3.0)
          receta = @s.all("#kardex tbody tr", text: "Receta de Montaje").first
          resaltar(receta, "Cada montaje facturado gastó su válvula, con el número de la factura.", 4.0) if receta
          quitar_resaltado
        end
      end

      def capitulo_dueno
        capitulo(9, "El dueño, desde cualquier lugar")
        paso("panel al cierre") do
          salir
          entrar("dueno@llantera.test")
          resaltar(@s.find("#kpis-panel"), "El dueño ve las ventas del día al momento, desde su celular si quiere.", 3.6)
          quitar_resaltado
          menu("Caja")
          resaltar(@s.find("#cajas"), "Y al final del día, el cierre de caja cuadra el efectivo billete por billete.", 3.8)
          quitar_resaltado
        end
      end

      def final
        paso("tarjeta final") do
          @estado[:texto] = ""
          @estado[:cursor] = false
          capitulo(nil, "Pruébalo en tu llantera")
          @estado[:capitulo] = ""
          tarjeta(titulo: "Corporativo 504",
                  subtitulo: "Pruébalo en tu llantera",
                  pie: "Etiquetas QR · Entradas y salidas escaneando · Servicios con receta · Facturación SAR · Caja y reportes",
                  aparecer: true)
          esperar(6.5)
        end
      end

      # ---------------------------------------------------------------- la pistola
      # Teclea el código rápido y manda Enter, como una pistola USB, en el campo "Escanear" del formulario.
      def escanear(codigo)
        campo = @s.find_field("Escanear")
        escribir(campo, codigo, rapido: true)
        campo.send_keys(:enter)
        @s.assert_selector(:field, "Escanear", with: "")
        esperar(0.8)
      end

      # En la caja, la pistola escribe en la búsqueda y el Enter agrega el producto exacto al carrito.
      def escanear_en_caja(codigo, producto)
        campo = @s.find_field("Buscar producto o escanear código")
        escribir(campo, codigo, rapido: true)
        campo.send_keys(:enter)
        @s.assert_selector("#pos-lineas [data-linea]", text: producto)
        @s.assert_selector(:field, "Buscar producto o escanear código", with: "")
        @s.assert_no_selector("turbo-frame#pos-productos[busy]") # tras el Enter, la lista de productos se recarga
        esperar(0.8)
      end
  end
end

DemoLlantera::Grabadora.new.grabar if $PROGRAM_NAME == __FILE__
