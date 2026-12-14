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
# Cómo graba (script/video/grabadora.rb): Chrome headless con Capybara (sin servidor propio). Cada cuadro se toma con el Chrome DevTools Protocol
# (Page.captureScreenshot) y se guarda con su marca de tiempo real; ffmpeg los une con el demuxer concat (cada cuadro dura
# lo que tardó el siguiente) y saca un H.264 a 30 fps. La capa visual (subtítulo, capítulo, cursor falso, resaltado y
# tarjetas) se inyecta por JS en document.documentElement con estilos por CSSOM: la app no se toca. window.print y
# window.confirm se neutralizan en el navegador para que ningún diálogo bloquee la captura.
# Al final escribe, junto al MP4, un .txt con los capítulos y sus tiempos.
require_relative "grabadora"

module DemoClinica
  include VideoDemo::Constantes # RAIZ, TMP, URL, CLAVE, ...

  SALIDA = File.expand_path(ENV.fetch("VIDEO_SALIDA", File.join(TMP, "corporativo504-demo-clinica-dental.mp4")))
  FOTO_PROVEEDOR = File.join(RAIZ, "db/seeds/archivos/factura_proveedor_demo.jpg")

  class Grabadora < VideoDemo::Grabadora
    private
      def salida = SALIDA
      def titulo_video = "Corporativo 504 · Demo para clínicas dentales"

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
          resaltar(@s.find("#avisos-cai"), "Te avisa a tiempo cuando tu CAI está por vencer o se te acaban los números autorizados.") if @s.has_css?("#avisos-cai", wait: 0)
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
          esperar(1.2) # la búsqueda del cliente por RTN vuelve a pintar el campo del nombre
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
          resaltar(@s.find("#avisos-admin"), "Con avisos de lo que necesita tu atención.", 3.0) if @s.has_css?("#avisos-admin", wait: 0)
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
  end
end

DemoClinica::Grabadora.new.grabar if $PROGRAM_NAME == __FILE__
