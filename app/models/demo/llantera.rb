# La llantera de demostración: llantas por medida y marca con su etiqueta QR, accesorios, servicios de taller con
# receta, proveedores con código, una compra, ventas en dos tiendas, caja chica y un conteo físico aplicado. La usan:
#   - db/seeds/llantera.rb: desarrollo y el servidor del video (3 usuarios, CAI inventado con forma real);
#   - bin/rails demo:llantera (lib/tasks/demo.rake): la cuenta de prueba en producción (un solo admin y un CAI que dice
#     DEMO-SIN-VALOR-FISCAL, para que ninguna factura impresa pase por real).
#
# Idempotente: se puede correr varias veces (find_or_initialize_by y bloques "una sola vez" dentro del tenant).
#
# Qué muestra:
#   - Etiquetas QR de 100×50 mm (docs/DECISIONES.md, "Etiquetas y escaneo"): una por modelo de llanta. Los códigos son
#     solo letras y números (LL + medida + marca), para que la pistola los teclee bien con cualquier teclado.
#   - Llantas de carro, de camioneta y de moto, accesorios (válvulas, pesas, parches, sensores, rines) y
#     servicios con receta: montaje y balanceo gasta una válvula y media tira de pesas; el pinchazo, un parche.
#   - Proveedores con código (PR01, PR02, PR03): el código va en la etiqueta para saber a quién se le compró (garantías).
#   - Una compra al distribuidor (PR01), ventas en caja (llantas con su montaje) y dos medidas bajo el mínimo.
#   - Medida y condición en cada llanta (buscar "205/55" trae todas las marcas), dos llantas usadas y la clave del
#     costo MURCIELAGO (1=M, 2=U, ... 0=O).
#   - Una segunda tienda (001) con su bodega, su caja y tres ventas, para los reportes por tienda.
#   - Caja chica de la tienda 000 con un fondo de L 1,000 y dos gastos (combustible y limpieza).
#   - Un conteo físico semanal ya aplicado (CONTEO-<id>): faltó un juego de tapones, que quedó como ajuste en el kardex.
#   - ISV: llantas, accesorios y servicios de taller al 15 % (no están en el Anexo I de la Ley del ISV).
class Demo::Llantera
  include Demo::CuentaDePrueba

  CARRO = "Llantas de carro"
  CAMIONETA = "Llantas de camioneta"
  MOTO = "Llantas de moto"
  ACCESORIO = "Accesorios"

  # codigo, nombre, categoria, precio (con ISV), costo, stock mínimo, existencia inicial (unidades)
  CATALOGO = [
    [ "LL1757013HK", "Llanta 175/70R13 Hankook Kinergy", CARRO, 165_000, 112_000, 8, 24 ],
    [ "LL1857014HK", "Llanta 185/70R14 Hankook Kinergy", CARRO, 189_000, 128_000, 8, 20 ],
    [ "LL1856515BS", "Llanta 185/65R15 Bridgestone Ecopia", CARRO, 215_000, 149_000, 8, 16 ],
    [ "LL1956515MI", "Llanta 195/65R15 Michelin Energy", CARRO, 245_000, 172_000, 8, 16 ],
    [ "LL1956515WL", "Llanta 195/65R15 Westlake RP18", CARRO, 168_000, 109_000, 8, 20 ],
    [ "LL2055516MI", "Llanta 205/55R16 Michelin Primacy", CARRO, 285_000, 201_000, 8, 12 ],
    [ "LL2055516HK", "Llanta 205/55R16 Hankook Ventus", CARRO, 239_000, 162_000, 8, 4 ],
    [ "LL2156016FS", "Llanta 215/60R16 Firestone Firehawk", CARRO, 262_000, 180_000, 4, 12 ],
    [ "LL2256517GY", "Llanta 225/65R17 Goodyear Assurance", CAMIONETA, 375_000, 262_000, 4, 12 ],
    [ "LL2357016BS", "Llanta 235/70R16 Bridgestone Dueler", CAMIONETA, 395_000, 276_000, 4, 8 ],
    [ "LL2457016KU", "Llanta 245/70R16 Kumho Road Venture", CAMIONETA, 412_000, 285_000, 4, 8 ],
    [ "LL2657016GY", "Llanta 265/70R16 Goodyear Wrangler A/T", CAMIONETA, 520_000, 368_000, 4, 3 ],
    [ "LL2657516BF", "Llanta 265/75R16 BFGoodrich All-Terrain", CAMIONETA, 610_000, 435_000, 4, 8 ],
    [ "LL2656517MI", "Llanta 265/65R17 Michelin LTX", CAMIONETA, 585_000, 412_000, 4, 8 ],
    [ "LL7R16LTFS", "Llanta 7.50R16 LT Firestone (camión liviano)", CAMIONETA, 465_000, 330_000, 2, 6 ],
    [ "LM909018PI", "Llanta de moto 90/90-18 Pirelli", MOTO, 89_000, 58_000, 6, 18 ],
    [ "LM1009018PI", "Llanta de moto 100/90-18 Pirelli", MOTO, 98_000, 64_000, 6, 14 ],
    [ "LM2751800CS", "Llanta de moto 2.75-18 CST", MOTO, 62_000, 39_000, 6, 20 ],
    # Usadas: se revisan y se venden por medida, con su etiqueta "USADA". El ISV queda al 15 % hasta que un contador
    # confirme otra cosa (docs/DECISIONES.md, "Llantera, cliente 2").
    [ "LU2055516US", "Llanta usada 205/55R16 (70 % de vida)", CARRO, 95_000, 45_000, 2, 6 ],
    [ "LU2657016US", "Llanta usada 265/70R16 (60 % de vida)", CAMIONETA, 160_000, 80_000, 2, 4 ],
    [ "ACVALVULA", "Válvula de hule TR413", ACCESORIO, 2_500, 900, 50, 200 ],
    [ "ACVALVTPMS", "Válvula con sensor de presión (TPMS)", ACCESORIO, 145_000, 98_000, 4, 8 ],
    [ "ACPESAS60", "Tira de pesas adhesivas 60 g", ACCESORIO, 6_000, 2_800, 20, 80 ],
    [ "ACPARCHE", "Parche para pinchazo radial", ACCESORIO, 3_500, 1_200, 30, 120 ],
    [ "ACRIN15", "Rin de acero 15 pulgadas", ACCESORIO, 185_000, 128_000, 2, 6 ],
    [ "ACRIN16", "Rin de aluminio 16 pulgadas", ACCESORIO, 420_000, 295_000, 2, 4 ],
    [ "ACTUERCAS", "Juego de tuercas de seguridad", ACCESORIO, 65_000, 38_000, 4, 10 ],
    [ "ACTAPON", "Tapones de válvula cromados (4)", ACCESORIO, 12_000, 4_500, 10, 40 ]
  ].freeze

  # Medida de cada llanta (la que sale grande en la etiqueta); los accesorios no llevan.
  MEDIDAS = {
    "LL1757013HK" => "175/70R13", "LL1857014HK" => "185/70R14", "LL1856515BS" => "185/65R15", "LL1956515MI" => "195/65R15",
    "LL1956515WL" => "195/65R15", "LL2055516MI" => "205/55R16", "LL2055516HK" => "205/55R16", "LL2156016FS" => "215/60R16",
    "LL2256517GY" => "225/65R17", "LL2357016BS" => "235/70R16", "LL2457016KU" => "245/70R16", "LL2657016GY" => "265/70R16",
    "LL2657516BF" => "265/75R16", "LL2656517MI" => "265/65R17", "LL7R16LTFS" => "7.50R16 LT", "LM909018PI" => "90/90-18",
    "LM1009018PI" => "100/90-18", "LM2751800CS" => "2.75-18", "LU2055516US" => "205/55R16", "LU2657016US" => "265/70R16"
  }.freeze

  # Servicios del taller (sin stock) y lo que gasta cada uno, en milésimas de la unidad del accesorio.
  SERVICIOS = {
    "SVMONTAJE" => [ "Montaje y balanceo (por llanta)", 15_000, { "ACVALVULA" => 1_000, "ACPESAS60" => 500 } ],
    "SVPINCHAZO" => [ "Reparación de pinchazo", 12_000, { "ACPARCHE" => 1_000 } ],
    "SVALINEACION" => [ "Alineación computarizada", 45_000, {} ],
    "SVROTACION" => [ "Rotación de llantas (juego de 4)", 20_000, {} ]
  }.freeze

  # Proveedores (nombres, RTN y teléfonos inventados). El código va en la etiqueta junto al QR.
  PROVEEDORES = [
    [ "PR01", "Distribuidora de Llantas del Norte", "05019015123450", "2556-1200", "Ventas mayoristas" ],
    [ "PR02", "Importadora de Accesorios Automotrices del Valle", "05019018654320", "2553-4410", "Mostrador de mayoreo" ],
    [ "PR03", "Comercial de Rines y Repuestos Centroamericana", nil, "2550-7788", nil ]
  ].freeze

  REFERENCIA_COMPRA = "000-001-01-00012870"
  COMPRA = [ [ "LL2055516MI", "8", "2010.00" ], [ "LL1956515WL", "8", "1090.00" ],
             [ "LL2657516BF", "4", "4350.00" ], [ "ACVALVULA", "100", "9.00" ] ].freeze

  # Las ventas de más de L 10,000 llevan los datos del cliente (Art. 11 num. 2): aquí, una empresa con RTN inventado.
  TRANSPORTES = [ "08019019123456", "Transportes del Valle, S. de R.L. (demo)" ].freeze
  # Ventas en el mostrador de la tienda 000: llantas con su montaje, que gasta válvulas y pesas.
  VENTAS = [
    [ [ [ "LL2055516MI", 4 ], [ "SVMONTAJE", 4 ], [ "SVALINEACION", 1 ] ], TRANSPORTES ],
    [ [ [ "LL1956515WL", 2 ], [ "SVMONTAJE", 2 ] ] ],
    [ [ [ "SVPINCHAZO", 1 ] ] ],
    [ [ [ "LM909018PI", 1 ], [ "ACTAPON", 1 ] ] ],
    [ [ [ "LL2657516BF", 4 ], [ "SVMONTAJE", 4 ], [ "ACTUERCAS", 1 ] ], TRANSPORTES ]
  ].freeze

  # La tienda 001: unas llantas en su bodega (unidades, costo) y tres ventas de llantas sueltas (sin montaje: los
  # accesorios solo están en la bodega de la 000).
  EXISTENCIAS_SUCURSAL = { "LL1956515WL" => [ 12, 109_000 ], "LL2156016FS" => [ 8, 162_000 ],
                           "LL2357016BS" => [ 6, 248_000 ], "LL2457016KU" => [ 6, 265_000 ] }.freeze
  VENTAS_SUCURSAL = [ [ "LL2156016FS", 2 ], [ "LL1956515WL", 2 ], [ "LL2357016BS", 1 ] ].freeze

  # La cuenta de prueba de producción (bin/rails demo:llantera): RTN y CAI (CAI_PRUEBA) que se ven inventados.
  RTN_PRUEBA = "00000000000505"
  NOMBRE_PRUEBA = "Llantera (demo)"

  # Un solo usuario (admin) con la contraseña que escribió quien corre la tarea; no se manda ningún correo.
  # Volver a correrla con el mismo correo le cambia la contraseña y no duplica nada.
  def self.cuenta_de_prueba!(email:, nombre:, clave:)
    admin_de_prueba!(email: email, nombre: nombre, clave: clave, rtn: RTN_PRUEBA) do |usuario|
      new(empresa: { rtn: RTN_PRUEBA, razon_social: NOMBRE_PRUEBA, nombre_comercial: NOMBRE_PRUEBA,
                     direccion: DIRECCION_PRUEBA, telefono: TELEFONO_PRUEBA, email: usuario.email },
          tiendas: [ { nombre: "Tienda principal", direccion: DIRECCION_PRUEBA, telefono: TELEFONO_PRUEBA },
                     { nombre: "Sucursal", direccion: DIRECCION_PRUEBA, telefono: TELEFONO_PRUEBA } ],
          usuarios: { usuario => "admin" }, cai: CAI_PRUEBA).cargar!
    end
  end

  # empresa:  atributos de la empresa; el rtn la identifica (14 dígitos).
  # tiendas:  atributos (nombre, direccion, telefono) de la tienda 000 y de la 001, en ese orden; bodega: y caja:
  #           (opcionales) nombran su bodega y su caja.
  # usuarios: { usuario => rol } ya guardados. Inventario, compra y conteo van a nombre del bodeguero, las ventas de la
  #           000 del cajero; la 001, la caja chica y la aplicación del conteo, del admin. Sin un rol, del admin.
  # cai:      texto del CAI para 01 y 06 de las dos cajas; sin él se inventa uno con la forma del SAR a partir del RTN.
  def initialize(empresa:, tiendas:, usuarios:, cai: nil, hoy: Time.now.in_time_zone("America/Tegucigalpa").to_date)
    @atributos_empresa = empresa
    @atributos_tiendas = tiendas
    @usuarios = usuarios
    @cai = cai
    @hoy = hoy
  end

  def cargar!
    ActsAsTenant.without_tenant do # sin_tenant: Empresa no es tenant; se busca por RTN antes de fijarla
      empresa = Empresa.find_or_initialize_by(rtn: @atributos_empresa.fetch(:rtn))
      empresa.update!(@atributos_empresa.merge(activa: true, formato_etiqueta: "qr", tamano_etiqueta: "100x50",
                                               clave_costo: "MURCIELAGO"))
      ActsAsTenant.with_tenant(empresa) { cargar_en(empresa) }
      empresa
    end
  end

  private
    def con_rol(rol) = @usuarios.key(rol) || @usuarios.key("admin") || raise(ArgumentError, "Falta un usuario admin")

    def cargar_en(empresa)
      tienda, caja, bodega = abrir_tienda(empresa, "000", @atributos_tiendas.fetch(0), "Bodega de llantas", "Mostrador")
      @usuarios.each do |usuario, rol|
        Membresia.find_or_initialize_by(usuario: usuario, empresa: empresa).update!(rol: rol, tienda_id: nil, activa: true)
      end

      productos = cargar_catalogo(bodega)
      servicios = cargar_servicios(productos)
      proveedores = cargar_proveedores
      registrar_compra(bodega, productos, proveedores.fetch("PR01")) unless Compra.exists?
      unless Factura.exists?(tienda: tienda)
        facturar(caja, con_rol("cajero"), 200_000,
                 VENTAS.map { |lineas, cliente| [ lineas.map { |codigo, n| [ productos.merge(servicios).fetch(codigo), n ] }, cliente ] })
      end

      sucursal, caja_sucursal, bodega_sucursal = abrir_tienda(empresa, "001", @atributos_tiendas.fetch(1), "Bodega sucursal",
                                                             "Mostrador sucursal")
      surtir_sucursal(bodega_sucursal, productos) unless Existencia.exists?(bodega: bodega_sucursal)
      unless Factura.exists?(tienda: sucursal)
        facturar(caja_sucursal, con_rol("admin"), 150_000,
                 VENTAS_SUCURSAL.map { |codigo, n| [ [ [ productos.fetch(codigo), n ] ] ] }, siempre_efectivo: true)
      end

      registrar_caja_chica(tienda) unless CajaChica.exists?(tienda: tienda)
      registrar_conteo(bodega) unless ConteoInventario.exists?
    end

    # Tienda en plan Total (inventario y reportes; el módulo demo no se toca) con su bodega, su caja 001 y el CAI.
    # atributos puede traer bodega: y caja: (nombres); si no, van los de por omisión.
    def abrir_tienda(empresa, establecimiento, atributos, nombre_bodega, nombre_caja)
      nombre_bodega = atributos.fetch(:bodega, nombre_bodega)
      nombre_caja = atributos.fetch(:caja, nombre_caja)
      tienda = Tienda.find_or_initialize_by(establecimiento: establecimiento)
      tienda.update!(atributos.except(:bodega, :caja).merge(plan: "total", modulos: (tienda.modulos || {}).merge("inventario" => true, "reportes" => true)))
      bodega = Bodega.find_or_create_by!(tienda: tienda, nombre: nombre_bodega)
      caja = Caja.find_or_initialize_by(tienda: tienda, punto_emision: "001")
      caja.update!(nombre: nombre_caja, bodega: bodega)
      { "01" => 3_000, "06" => 1_000 }.each do |tipo, final|
        cai = @cai || cai_inventado(empresa, establecimiento, tipo)
        CaiRango.find_or_initialize_by(caja: caja, tipo_documento: tipo, cai: cai)
                .update!(rango_inicial: 1, rango_final: final, fecha_limite: @hoy + 300, activo: true)
        SerieDocumento.find_or_create_by!(caja: caja, tipo_documento: tipo)
      end
      [ tienda, caja, bodega ]
    end

    # El mismo CAI que dejaba el seed antes de esta clase (la 000 sin establecimiento en la semilla), para que una base
    # de desarrollo ya cargada no gane rangos nuevos.
    def cai_inventado(empresa, establecimiento, tipo)
      semilla = establecimiento == "000" ? "llantera-#{empresa.rtn}-#{tipo}" : "llantera-#{empresa.rtn}-#{establecimiento}-#{tipo}"
      hex = Digest::SHA256.hexdigest(semilla).upcase
      [ hex[0, 6], hex[6, 6], hex[12, 6], hex[18, 6], hex[24, 6], hex[30, 2] ].join("-")
    end

    def cargar_catalogo(bodega)
      CATALOGO.to_h do |codigo, nombre, categoria, precio, costo, minimo, inicial|
        producto = Producto.find_or_initialize_by(codigo: codigo)
        condicion = (codigo.start_with?("LU") ? "usada" : "nueva") if MEDIDAS.key?(codigo)
        producto.update!(nombre: nombre, categoria: categoria, unidad: "UND", precio_centavos: precio, tipo_isv: "g15",
                         stock_minimo_milesimas: minimo * 1_000, medida: MEDIDAS[codigo], condicion: condicion)
        unless Existencia.exists?(producto: producto)
          Inventario::Kardex.registrar!(bodega: bodega, producto: producto, tipo: :compra,
                                        cantidad_milesimas: inicial * 1_000, costo_unit_centavos: costo,
                                        referencia: "INVENTARIO-INICIAL", usuario: con_rol("bodeguero"),
                                        proveedor: "Inventario inicial")
        end
        [ codigo, producto ]
      end
    end

    def cargar_servicios(productos)
      SERVICIOS.to_h do |codigo, (nombre, precio, receta)|
        servicio = Producto.find_or_initialize_by(codigo: codigo)
        servicio.update!(nombre: nombre, categoria: "Servicios de taller", unidad: "UND", precio_centavos: precio,
                         tipo_isv: "g15", servicio: true, stock_minimo_milesimas: 0)
        RecetaItem.reemplazar!(servicio, receta.map { |insumo, milesimas| { insumo: productos.fetch(insumo), cantidad_milesimas: milesimas } })
        [ codigo, servicio ]
      end
    end

    def cargar_proveedores
      proveedores = PROVEEDORES.to_h do |codigo, nombre, rtn, telefono, contacto|
        proveedor = Proveedor.find_or_initialize_by(codigo: codigo)
        proveedor.update!(nombre: nombre, rtn: rtn, telefono: telefono, contacto: contacto, activo: true)
        [ codigo, proveedor ]
      end
      # Una base que ya tenía la compra demo de antes de los proveedores: se le enlaza el distribuidor.
      Compra.where(proveedor_id: nil, referencia: REFERENCIA_COMPRA).update_all(proveedor_id: proveedores.fetch("PR01").id)
      proveedores
    end

    # La compra de la semana al distribuidor.
    def registrar_compra(bodega, productos, distribuidor)
      compra = Inventario::Compra.new(
        bodegas: Bodega.where(id: bodega.id), usuario: con_rol("bodeguero"), bodega_id: bodega.id,
        proveedor_id: distribuidor.id.to_s, referencia: REFERENCIA_COMPRA, nota: "Pedido semanal",
        lineas: COMPRA.each_with_index.to_h { |(codigo, cantidad, costo), i| [ i.to_s, { producto_id: productos.fetch(codigo).id.to_s, cantidad:, costo: } ] }
      )
      compra.guardar or raise "No se pudo registrar la compra demo: #{compra.errors.full_messages.to_sentence}"
    end

    def surtir_sucursal(bodega, productos)
      EXISTENCIAS_SUCURSAL.each do |codigo, (unidades, costo)|
        Inventario::Kardex.registrar!(bodega: bodega, producto: productos.fetch(codigo), tipo: :compra,
                                      cantidad_milesimas: unidades * 1_000, costo_unit_centavos: costo,
                                      referencia: "INVENTARIO-INICIAL", usuario: con_rol("bodeguero"),
                                      proveedor: "Inventario inicial")
      end
    end

    # ventas: [[[producto, unidades], ...], cliente (nil o [rtn, nombre])]. Una venta sí y otra no con tarjeta, salvo
    # siempre_efectivo. La caja queda abierta para que se pueda cerrar.
    def facturar(caja, usuario, fondo, ventas, siempre_efectivo: false)
      sesion = caja.sesion_abierta || SesionCaja.abrir!(caja: caja, usuario: usuario, fondo_inicial_centavos: fondo)
      cobro = Ventas::Cobrar.new(sesion_caja: sesion, usuario: usuario)
      ventas.each_with_index do |(lineas, cliente), i|
        efectivo = siempre_efectivo || i.even?
        cobro.cobrar!(lineas: lineas.map { |producto, n| { producto: producto, cantidad_milesimas: n * 1_000, descuento_centavos: 0 } },
                      forma: efectivo ? :efectivo : :tarjeta, cliente_documento: cliente&.first, cliente_nombre: cliente&.last,
                      efectivo_recibido_centavos: (3_000_000 if efectivo), referencia: ("POS-#{2000 + i}" unless efectivo),
                      token_cobro: SecureRandom.hex(16))
      end
    end

    # Fondo de L 1,000 y dos gastos del día.
    def registrar_caja_chica(tienda)
      caja_chica = CajaChica.create!(tienda: tienda, fondo_centavos: 100_000)
      [ [ "combustible", "85.00", "Gasolina de la moto de entregas" ],
        [ "limpieza", "142.50", "Desengrasante y franelas para el taller" ] ].each do |categoria, monto, descripcion|
        gasto = CajaChica::Operacion.new(caja_chica: caja_chica, usuario: con_rol("admin"), tipo: "gasto", monto: monto,
                                         categoria: categoria, descripcion: descripcion)
        gasto.guardar or raise "No se pudo registrar el gasto demo: #{gasto.errors.full_messages.to_sentence}"
      end
    end

    # El conteo semanal con la pistola, ya aplicado: todo cuadró salvo un juego de tapones que faltó.
    def registrar_conteo(bodega)
      conteo = ConteoInventario.create!(bodega: bodega, iniciado_por: con_rol("bodeguero"), nota: "Conteo semanal (demo)")
      lectura = Inventario::Conteo::Lectura.new(conteo)
      Existencia.where(bodega: bodega).where("cantidad_milesimas > 0").includes(:producto).find_each do |existencia|
        contado = existencia.cantidad_milesimas - (existencia.producto.codigo == "ACTAPON" ? 1_000 : 0)
        lectura.sumar!(producto_id: existencia.producto_id, cantidad: Cantidad.formatear(contado)) if contado.positive?
      end
      Inventario::Conteo::Flujo.cerrar!(conteo)
      Inventario::Conteo::Flujo.aplicar!(conteo, con_rol("admin"))
    end
end
