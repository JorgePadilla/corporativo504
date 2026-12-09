# Demo de una llantera: llantas por medida y marca con su etiqueta QR, accesorios y servicios de taller.
#   bin/rails runner db/seeds/llantera.rb
#
# Idempotente: se puede correr varias veces. Corre sobre la base de desarrollo; no en producción salvo SEED_DEMO=1.
# Datos inventados (empresa, RTN, CAI y personas). Contraseña: SEED_PASSWORD (por defecto "demo-504-demo").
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
#   - Una segunda sucursal (Salida a La Lima) con su caja y tres ventas, para el reporte de ventas por tienda.
#   - Caja chica de la tienda con un fondo de L 1,000 y dos gastos (combustible y limpieza).
#   - Un conteo físico semanal ya aplicado (CONTEO-<id>): faltó un juego de tapones, que quedó como ajuste en el kardex.
#   - ISV: llantas, accesorios y servicios de taller al 15 % (no están en el Anexo I de la Ley del ISV).
if Rails.env.production? && ENV["SEED_DEMO"] != "1"
  puts "llantera: en producción no se carga (para cargarlo a propósito: SEED_DEMO=1)."
  return
end

clave = ENV.fetch("SEED_PASSWORD", "demo-504-demo")
hoy = Time.now.in_time_zone("America/Tegucigalpa").to_date

usuario = lambda do |email, nombre|
  Usuario.find_or_initialize_by(email: email).tap do |u|
    u.nombre = nombre
    u.activo = true
    u.password = clave if u.new_record?
    u.save!
  end
end

ActsAsTenant.without_tenant do
  empresa = Empresa.find_or_initialize_by(rtn: "05019026000031")
  empresa.update!(razon_social: "Llantas y Servicios del Valle, S. de R.L.", nombre_comercial: "Llantera Demo 504",
                  direccion: "Bulevar del Norte, frente a la gasolinera, San Pedro Sula", telefono: "2551-5040",
                  email: "ventas@llantera-demo.hn", activa: true, formato_etiqueta: "qr", tamano_etiqueta: "100x50",
                  clave_costo: "MURCIELAGO")

  ActsAsTenant.with_tenant(empresa) do
    tienda = Tienda.find_or_initialize_by(establecimiento: "000")
    tienda.update!(nombre: "Llantera Bulevar del Norte", direccion: "Bulevar del Norte, San Pedro Sula", telefono: "2551-5040",
                   plan: "total", modulos: { "inventario" => true, "reportes" => true })
    bodega = Bodega.find_or_create_by!(tienda: tienda, nombre: "Bodega de llantas")
    caja = Caja.find_or_initialize_by(tienda: tienda, punto_emision: "001")
    caja.update!(nombre: "Mostrador", bodega: bodega)

    { "01" => 3_000, "06" => 1_000 }.each do |tipo, final|
      cai = Digest::SHA256.hexdigest("llantera-#{empresa.rtn}-#{tipo}").upcase
      cai = [ cai[0, 6], cai[6, 6], cai[12, 6], cai[18, 6], cai[24, 6], cai[30, 2] ].join("-")
      CaiRango.find_or_initialize_by(caja: caja, tipo_documento: tipo, cai: cai)
              .update!(rango_inicial: 1, rango_final: final, fecha_limite: hoy + 300, activo: true)
      SerieDocumento.find_or_create_by!(caja: caja, tipo_documento: tipo)
    end

    dueno = usuario.("dueno@llantera.test", "Rafael Ruedas")
    mostrador = usuario.("mostrador@llantera.test", "Carla Caja")
    bodeguero = usuario.("bodega@llantera.test", "Beto Bodega")
    { dueno => "admin", mostrador => "cajero", bodeguero => "bodeguero" }.each do |u, rol|
      Membresia.find_or_initialize_by(usuario: u, empresa: empresa).update!(rol: rol, tienda_id: nil, activa: true)
    end

    # codigo, nombre, categoria, precio (con ISV), costo, stock mínimo, existencia inicial (unidades)
    carro = "Llantas de carro"
    camioneta = "Llantas de camioneta"
    moto = "Llantas de moto"
    accesorio = "Accesorios"
    catalogo = [
      [ "LL1757013HK", "Llanta 175/70R13 Hankook Kinergy", carro, 165_000, 112_000, 8, 24 ],
      [ "LL1857014HK", "Llanta 185/70R14 Hankook Kinergy", carro, 189_000, 128_000, 8, 20 ],
      [ "LL1856515BS", "Llanta 185/65R15 Bridgestone Ecopia", carro, 215_000, 149_000, 8, 16 ],
      [ "LL1956515MI", "Llanta 195/65R15 Michelin Energy", carro, 245_000, 172_000, 8, 16 ],
      [ "LL1956515WL", "Llanta 195/65R15 Westlake RP18", carro, 168_000, 109_000, 8, 20 ],
      [ "LL2055516MI", "Llanta 205/55R16 Michelin Primacy", carro, 285_000, 201_000, 8, 12 ],
      [ "LL2055516HK", "Llanta 205/55R16 Hankook Ventus", carro, 239_000, 162_000, 8, 4 ],
      [ "LL2156016FS", "Llanta 215/60R16 Firestone Firehawk", carro, 262_000, 180_000, 4, 12 ],
      [ "LL2256517GY", "Llanta 225/65R17 Goodyear Assurance", camioneta, 375_000, 262_000, 4, 12 ],
      [ "LL2357016BS", "Llanta 235/70R16 Bridgestone Dueler", camioneta, 395_000, 276_000, 4, 8 ],
      [ "LL2457016KU", "Llanta 245/70R16 Kumho Road Venture", camioneta, 412_000, 285_000, 4, 8 ],
      [ "LL2657016GY", "Llanta 265/70R16 Goodyear Wrangler A/T", camioneta, 520_000, 368_000, 4, 3 ],
      [ "LL2657516BF", "Llanta 265/75R16 BFGoodrich All-Terrain", camioneta, 610_000, 435_000, 4, 8 ],
      [ "LL2656517MI", "Llanta 265/65R17 Michelin LTX", camioneta, 585_000, 412_000, 4, 8 ],
      [ "LL7R16LTFS", "Llanta 7.50R16 LT Firestone (camión liviano)", camioneta, 465_000, 330_000, 2, 6 ],
      [ "LM909018PI", "Llanta de moto 90/90-18 Pirelli", moto, 89_000, 58_000, 6, 18 ],
      [ "LM1009018PI", "Llanta de moto 100/90-18 Pirelli", moto, 98_000, 64_000, 6, 14 ],
      [ "LM2751800CS", "Llanta de moto 2.75-18 CST", moto, 62_000, 39_000, 6, 20 ],
      # Usadas: se revisan y se venden por medida, con su etiqueta "USADA". El ISV queda al 15 % hasta que el contador
      # del cliente confirme otra cosa (docs/DECISIONES.md, "Llantera, cliente 2").
      [ "LU2055516US", "Llanta usada 205/55R16 (70 % de vida)", carro, 95_000, 45_000, 2, 6 ],
      [ "LU2657016US", "Llanta usada 265/70R16 (60 % de vida)", camioneta, 160_000, 80_000, 2, 4 ],
      [ "ACVALVULA", "Válvula de hule TR413", accesorio, 2_500, 900, 50, 200 ],
      [ "ACVALVTPMS", "Válvula con sensor de presión (TPMS)", accesorio, 145_000, 98_000, 4, 8 ],
      [ "ACPESAS60", "Tira de pesas adhesivas 60 g", accesorio, 6_000, 2_800, 20, 80 ],
      [ "ACPARCHE", "Parche para pinchazo radial", accesorio, 3_500, 1_200, 30, 120 ],
      [ "ACRIN15", "Rin de acero 15 pulgadas", accesorio, 185_000, 128_000, 2, 6 ],
      [ "ACRIN16", "Rin de aluminio 16 pulgadas", accesorio, 420_000, 295_000, 2, 4 ],
      [ "ACTUERCAS", "Juego de tuercas de seguridad", accesorio, 65_000, 38_000, 4, 10 ],
      [ "ACTAPON", "Tapones de válvula cromados (4)", accesorio, 12_000, 4_500, 10, 40 ]
    ]

    # Medida de cada llanta (la que sale grande en la etiqueta); los accesorios no llevan.
    medidas = {
      "LL1757013HK" => "175/70R13", "LL1857014HK" => "185/70R14", "LL1856515BS" => "185/65R15", "LL1956515MI" => "195/65R15",
      "LL1956515WL" => "195/65R15", "LL2055516MI" => "205/55R16", "LL2055516HK" => "205/55R16", "LL2156016FS" => "215/60R16",
      "LL2256517GY" => "225/65R17", "LL2357016BS" => "235/70R16", "LL2457016KU" => "245/70R16", "LL2657016GY" => "265/70R16",
      "LL2657516BF" => "265/75R16", "LL2656517MI" => "265/65R17", "LL7R16LTFS" => "7.50R16 LT", "LM909018PI" => "90/90-18",
      "LM1009018PI" => "100/90-18", "LM2751800CS" => "2.75-18", "LU2055516US" => "205/55R16", "LU2657016US" => "265/70R16"
    }

    productos = catalogo.to_h do |codigo, nombre, categoria, precio, costo, minimo, inicial|
      producto = Producto.find_or_initialize_by(codigo: codigo)
      condicion = (codigo.start_with?("LU") ? "usada" : "nueva") if medidas.key?(codigo)
      producto.update!(nombre: nombre, categoria: categoria, unidad: "UND", precio_centavos: precio, tipo_isv: "g15",
                       stock_minimo_milesimas: minimo * 1_000, medida: medidas[codigo], condicion: condicion)
      unless Existencia.exists?(producto: producto)
        Inventario::Kardex.registrar!(bodega: bodega, producto: producto, tipo: :compra,
                                      cantidad_milesimas: inicial * 1_000, costo_unit_centavos: costo,
                                      referencia: "INVENTARIO-INICIAL", usuario: bodeguero,
                                      proveedor: "Inventario inicial")
      end
      [ codigo, producto ]
    end

    # Servicios del taller (sin stock) y lo que gasta cada uno, en milésimas de la unidad del accesorio.
    servicios = {
      "SVMONTAJE" => [ "Montaje y balanceo (por llanta)", 15_000, { "ACVALVULA" => 1_000, "ACPESAS60" => 500 } ],
      "SVPINCHAZO" => [ "Reparación de pinchazo", 12_000, { "ACPARCHE" => 1_000 } ],
      "SVALINEACION" => [ "Alineación computarizada", 45_000, {} ],
      "SVROTACION" => [ "Rotación de llantas (juego de 4)", 20_000, {} ]
    }.to_h do |codigo, (nombre, precio, receta)|
      servicio = Producto.find_or_initialize_by(codigo: codigo)
      servicio.update!(nombre: nombre, categoria: "Servicios de taller", unidad: "UND", precio_centavos: precio,
                       tipo_isv: "g15", servicio: true, stock_minimo_milesimas: 0)
      RecetaItem.reemplazar!(servicio, receta.map { |insumo, milesimas| { insumo: productos.fetch(insumo), cantidad_milesimas: milesimas } })
      [ codigo, servicio ]
    end

    # Proveedores (nombres, RTN y teléfonos inventados). El código va en la etiqueta junto al QR.
    proveedores = [
      [ "PR01", "Distribuidora de Llantas del Norte", "05019015123450", "2556-1200", "Ventas mayoristas" ],
      [ "PR02", "Importadora de Accesorios Automotrices del Valle", "05019018654320", "2553-4410", "Mostrador de mayoreo" ],
      [ "PR03", "Comercial de Rines y Repuestos Centroamericana", nil, "2550-7788", nil ]
    ].to_h do |codigo, nombre, rtn, telefono, contacto|
      proveedor = Proveedor.find_or_initialize_by(codigo: codigo)
      proveedor.update!(nombre: nombre, rtn: rtn, telefono: telefono, contacto: contacto, activo: true)
      [ codigo, proveedor ]
    end
    distribuidor = proveedores.fetch("PR01")
    # Una base que ya tenía la compra demo de antes de los proveedores: se le enlaza el distribuidor.
    Compra.where(proveedor_id: nil, referencia: "000-001-01-00012870").update_all(proveedor_id: distribuidor.id)

    # La compra de la semana al distribuidor (una sola vez).
    unless Compra.exists?
      compra = Inventario::Compra.new(
        bodegas: Bodega.where(id: bodega.id), usuario: bodeguero, bodega_id: bodega.id,
        proveedor_id: distribuidor.id.to_s, referencia: "000-001-01-00012870",
        nota: "Pedido semanal",
        lineas: [ [ "LL2055516MI", "8", "2010.00" ], [ "LL1956515WL", "8", "1090.00" ],
                  [ "LL2657516BF", "4", "4350.00" ], [ "ACVALVULA", "100", "9.00" ] ]
                  .each_with_index.to_h { |(codigo, cantidad, costo), i| [ i.to_s, { producto_id: productos.fetch(codigo).id.to_s, cantidad:, costo: } ] }
      )
      compra.guardar or raise "No se pudo registrar la compra demo: #{compra.errors.full_messages.to_sentence}"
    end

    # Ventas en el mostrador: llantas con su montaje, que gasta válvulas y pesas.
    unless Factura.exists?
      sesion = caja.sesion_abierta || SesionCaja.abrir!(caja: caja, usuario: mostrador, fondo_inicial_centavos: 200_000)
      cobro = Ventas::Cobrar.new(sesion_caja: sesion, usuario: mostrador)
      todos = productos.merge(servicios)
      # Las ventas de más de L 10,000 llevan los datos del cliente (Art. 11 num. 2): aquí, una empresa con RTN.
      transportes = [ "08019019123456", "Transportes del Valle, S. de R.L. (demo)" ]
      [ [ [ [ "LL2055516MI", 4 ], [ "SVMONTAJE", 4 ], [ "SVALINEACION", 1 ] ], transportes ],
        [ [ [ "LL1956515WL", 2 ], [ "SVMONTAJE", 2 ] ] ],
        [ [ [ "SVPINCHAZO", 1 ] ] ],
        [ [ [ "LM909018PI", 1 ], [ "ACTAPON", 1 ] ] ],
        [ [ [ "LL2657516BF", 4 ], [ "SVMONTAJE", 4 ], [ "ACTUERCAS", 1 ] ], transportes ] ].each_with_index do |(venta_lineas, cliente), i|
        lineas = venta_lineas.map do |codigo, unidades|
          { producto: todos.fetch(codigo), cantidad_milesimas: unidades * 1_000, descuento_centavos: 0 }
        end
        cobro.cobrar!(lineas: lineas, forma: i.even? ? :efectivo : :tarjeta,
                      cliente_documento: cliente&.first, cliente_nombre: cliente&.last,
                      efectivo_recibido_centavos: (3_000_000 if i.even?), referencia: ("POS-#{2000 + i}" if i.odd?),
                      token_cobro: SecureRandom.hex(16))
      end
    end

    # Segunda sucursal, para el reporte de ventas por tienda: su bodega con unas llantas, su caja con CAI y tres ventas
    # de llantas sueltas (sin montaje: los accesorios solo están en la bodega del bulevar).
    sucursal = Tienda.find_or_initialize_by(establecimiento: "001")
    sucursal.update!(nombre: "Llantera Salida a La Lima", direccion: "Salida a La Lima, San Pedro Sula", telefono: "2557-3030",
                     plan: "total", modulos: { "inventario" => true, "reportes" => true })
    bodega_sucursal = Bodega.find_or_create_by!(tienda: sucursal, nombre: "Bodega La Lima")
    caja_sucursal = Caja.find_or_initialize_by(tienda: sucursal, punto_emision: "001")
    caja_sucursal.update!(nombre: "Mostrador La Lima", bodega: bodega_sucursal)
    { "01" => 3_000, "06" => 1_000 }.each do |tipo, final|
      cai = Digest::SHA256.hexdigest("llantera-#{empresa.rtn}-001-#{tipo}").upcase
      cai = [ cai[0, 6], cai[6, 6], cai[12, 6], cai[18, 6], cai[24, 6], cai[30, 2] ].join("-")
      CaiRango.find_or_initialize_by(caja: caja_sucursal, tipo_documento: tipo, cai: cai)
              .update!(rango_inicial: 1, rango_final: final, fecha_limite: hoy + 300, activo: true)
      SerieDocumento.find_or_create_by!(caja: caja_sucursal, tipo_documento: tipo)
    end
    unless Existencia.exists?(bodega: bodega_sucursal)
      { "LL1956515WL" => [ 12, 109_000 ], "LL2156016FS" => [ 8, 162_000 ], "LL2357016BS" => [ 6, 248_000 ],
        "LL2457016KU" => [ 6, 265_000 ] }.each do |codigo, (unidades, costo)|
        Inventario::Kardex.registrar!(bodega: bodega_sucursal, producto: productos.fetch(codigo), tipo: :compra,
                                      cantidad_milesimas: unidades * 1_000, costo_unit_centavos: costo,
                                      referencia: "INVENTARIO-INICIAL", usuario: bodeguero, proveedor: "Inventario inicial")
      end
    end
    unless Factura.exists?(tienda: sucursal)
      sesion = caja_sucursal.sesion_abierta || SesionCaja.abrir!(caja: caja_sucursal, usuario: dueno, fondo_inicial_centavos: 150_000)
      cobro = Ventas::Cobrar.new(sesion_caja: sesion, usuario: dueno)
      [ [ "LL2156016FS", 2 ], [ "LL1956515WL", 2 ], [ "LL2357016BS", 1 ] ].each do |codigo, unidades|
        cobro.cobrar!(lineas: [ { producto: productos.fetch(codigo), cantidad_milesimas: unidades * 1_000, descuento_centavos: 0 } ],
                      forma: :efectivo, efectivo_recibido_centavos: 3_000_000, token_cobro: SecureRandom.hex(16))
      end
    end

    # Caja chica de la tienda: fondo de L 1,000 y dos gastos del día (una sola vez).
    unless CajaChica.exists?(tienda: tienda)
      caja_chica = CajaChica.create!(tienda: tienda, fondo_centavos: 100_000)
      [ [ "combustible", "85.00", "Gasolina de la moto de entregas" ],
        [ "limpieza", "142.50", "Desengrasante y franelas para el taller" ] ].each do |categoria, monto, descripcion|
        gasto = CajaChica::Operacion.new(caja_chica: caja_chica, usuario: dueno, tipo: "gasto", monto: monto,
                                         categoria: categoria, descripcion: descripcion)
        gasto.guardar or raise "No se pudo registrar el gasto demo: #{gasto.errors.full_messages.to_sentence}"
      end
    end

    # El conteo semanal con la pistola, ya aplicado (una sola vez): todo cuadró salvo un juego de tapones que faltó.
    unless ConteoInventario.exists?
      conteo = ConteoInventario.create!(bodega: bodega, iniciado_por: bodeguero, nota: "Conteo semanal (demo)")
      lectura = Inventario::Conteo::Lectura.new(conteo)
      Existencia.where(bodega: bodega).where("cantidad_milesimas > 0").includes(:producto).find_each do |existencia|
        contado = existencia.cantidad_milesimas - (existencia.producto.codigo == "ACTAPON" ? 1_000 : 0)
        lectura.sumar!(producto_id: existencia.producto_id, cantidad: Cantidad.formatear(contado)) if contado.positive?
      end
      Inventario::Conteo::Flujo.cerrar!(conteo)
      Inventario::Conteo::Flujo.aplicar!(conteo, dueno)
    end
  end

  puts <<~TEXTO

    Llantera demo (contraseña: #{clave})
      dueno@llantera.test       admin      · todo: catálogo, etiquetas, compras, caja chica, reportes, usuarios, aplica conteos
      mostrador@llantera.test   cajero     · vende llantas y servicios en la caja Mostrador
      bodega@llantera.test      bodeguero  · recibe mercadería escaneando, imprime etiquetas, ajustes, conteo físico
  TEXTO
end
