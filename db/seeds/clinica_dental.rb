# Demo de una clínica dental: insumos que se gastan con cada paciente y productos de higiene que se venden.
#   bin/rails runner db/seeds/clinica_dental.rb
#
# Idempotente: se puede correr varias veces. Corre sobre la base de desarrollo; no en producción salvo SEED_DEMO=1.
# Datos inventados (empresa, RTN, CAI y personas). Contraseña: SEED_PASSWORD (por defecto "demo-504-demo").
#
# Qué muestra:
#   - Catálogo con dos categorías: "Higiene (venta)" (cepillos, interdentales, enjuagues, pastas, hilo) e
#     "Insumos clínicos" (guantes, resinas, brochas de profilaxis, pasta profiláctica, mascarillas, eyectores).
#   - Servicios sin stock (consulta, limpieza, restauración, blanqueamiento) con receta: al facturarlos restan sus insumos.
#     ISV (docs/SAR.md, "Exenciones y tarifas del ISV"): los servicios odontológicos van exentos como "demás servicios
#     médicos, de diagnóstico y quirúrgicos" (Ley del ISV Art. 15 d; Acuerdo 424-2018 Art. 1 num. 8). Es la lectura
#     razonable, pero ninguna norma nombra la odontología: confirmarlo con el contador o con una consulta al SAR. El
#     blanqueamiento es estético y va al 15 % (la exención excluye "los servicios de tratamiento de belleza estética").
#   - Productos de higiene bucal al 15 %: pasta, cepillos, hilo y enjuague no están en el Anexo I.
#   - Compra al proveedor con varias líneas y la foto de su factura (db/seeds/archivos/, imagen de demostración).
#   - Orden de consumo interno: los insumos que pide la asistente, restados de un solo.
#   - Ventas facturadas en caja (factura 01 con CAI): higiene y servicios, en la misma venta.
#   - Kardex por producto y existencias bajo mínimo para cuadrar a fin de mes.
if Rails.env.production? && ENV["SEED_DEMO"] != "1"
  puts "clinica_dental: en producción no se carga (para cargarlo a propósito: SEED_DEMO=1)."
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
  empresa = Empresa.find_or_initialize_by(rtn: "08019024000017")
  empresa.update!(razon_social: "Clínica Dental Sonrisa, S. de R.L.", nombre_comercial: "Clínica Dental Sonrisa (demo)",
                  direccion: "Col. Los Andes, 7 calle, San Pedro Sula", telefono: "2550-5040",
                  email: "recepcion@sonrisa-demo.hn", activa: true)

  ActsAsTenant.with_tenant(empresa) do
    tienda = Tienda.find_or_initialize_by(establecimiento: "000")
    tienda.update!(nombre: "Clínica Los Andes", direccion: "Col. Los Andes, San Pedro Sula", telefono: "2550-5040",
                   plan: "total", modulos: { "inventario" => true, "reportes" => true })
    bodega = Bodega.find_or_create_by!(tienda: tienda, nombre: "Bodega de la clínica")
    caja = Caja.find_or_initialize_by(tienda: tienda, punto_emision: "001")
    caja.update!(nombre: "Recepción", bodega: bodega)

    { "01" => 2_000, "06" => 1_000 }.each do |tipo, final|
      cai = Digest::SHA256.hexdigest("clinica-#{empresa.rtn}-#{tipo}").upcase
      cai = [ cai[0, 6], cai[6, 6], cai[12, 6], cai[18, 6], cai[24, 6], cai[30, 2] ].join("-")
      CaiRango.find_or_initialize_by(caja: caja, tipo_documento: tipo, cai: cai)
              .update!(rango_inicial: 1, rango_final: final, fecha_limite: hoy + 300, activo: true)
      SerieDocumento.find_or_create_by!(caja: caja, tipo_documento: tipo)
    end

    doctor = usuario.("doctor@clinica.test", "Dr. Daniel Demo")
    recepcion = usuario.("recepcion@clinica.test", "Rebeca Recepción")
    asistente = usuario.("asistente@clinica.test", "Alicia Asistente")
    { doctor => "admin", recepcion => "cajero", asistente => "bodeguero" }.each do |u, rol|
      Membresia.find_or_initialize_by(usuario: u, empresa: empresa).update!(rol: rol, tienda_id: nil, activa: true)
    end

    # codigo, nombre, categoria, precio (con ISV), costo, stock mínimo, compra inicial (unidades)
    venta = "Higiene (venta)"
    insumo = "Insumos clínicos"
    catalogo = [
      [ "HIG-CEP-SUAVE", "Cepillo dental suave", venta, 6_500, 3_800, 10, 60 ],
      [ "HIG-CEP-ORTO", "Cepillo de ortodoncia", venta, 9_500, 5_500, 5, 24 ],
      [ "HIG-INTERDENT", "Cepillos interdentales (paquete de 6)", venta, 14_500, 8_900, 6, 30 ],
      [ "HIG-ENJ-500", "Enjuague bucal 500 ml", venta, 16_500, 10_200, 10, 48 ],
      [ "HIG-PASTA-SENS", "Pasta dental para sensibilidad 100 g", venta, 12_000, 7_400, 10, 40 ],
      [ "HIG-HILO", "Hilo dental 50 m", venta, 7_500, 4_200, 8, 36 ],
      [ "INS-GUANTES-M", "Guantes de nitrilo talla M (caja de 100)", insumo, 0, 24_000, 10, 100 ],
      [ "INS-RESINA-A2", "Resina compuesta A2 (jeringa 4 g)", insumo, 0, 68_000, 4, 12 ],
      [ "INS-BROCHA-PROF", "Brocha de profilaxis (paquete de 100)", insumo, 0, 42_000, 2, 6 ],
      [ "INS-PASTA-PROF", "Pasta profiláctica (frasco 340 g)", insumo, 0, 35_000, 2, 8 ],
      [ "INS-MASCARILLA", "Mascarillas desechables (caja de 50)", insumo, 0, 9_500, 5, 30 ],
      [ "INS-EYECTOR", "Eyectores de saliva (bolsa de 100)", insumo, 0, 12_000, 3, 15 ],
      # Catálogo ampliado (30 más) para ver el inventario con volumen real. Algunos arrancan bajo el mínimo.
      [ "HIG-CEP-NINO", "Cepillo dental infantil", venta, 5_500, 3_100, 10, 40 ],
      [ "HIG-CEP-ELEC", "Cepillo eléctrico recargable", venta, 85_000, 58_000, 2, 6 ],
      [ "HIG-REPUESTO", "Repuestos para cepillo eléctrico (2 unidades)", venta, 32_000, 21_000, 3, 10 ],
      [ "HIG-PASTA-NINO", "Pasta dental infantil 75 g", venta, 9_000, 5_300, 8, 30 ],
      [ "HIG-PASTA-BLANQ", "Pasta dental blanqueadora 100 g", venta, 13_500, 8_200, 8, 24 ],
      [ "HIG-ENJ-NINO", "Enjuague bucal infantil 250 ml", venta, 11_000, 6_600, 6, 4 ],
      [ "HIG-HILO-CERA", "Hilo dental encerado con menta 50 m", venta, 8_500, 4_900, 8, 30 ],
      [ "HIG-IRRIGADOR", "Irrigador bucal portátil", venta, 120_000, 82_000, 1, 3 ],
      [ "HIG-LIMP-LENG", "Limpiador de lengua", venta, 4_500, 2_200, 6, 20 ],
      [ "HIG-PROT-ADH", "Adhesivo para prótesis dental 40 g", venta, 18_500, 11_800, 4, 3 ],
      [ "HIG-TAB-PROT", "Tabletas limpiadoras de prótesis (30)", venta, 15_000, 9_400, 4, 12 ],
      [ "HIG-CERA-ORTO", "Cera de ortodoncia", venta, 6_000, 3_000, 6, 25 ],
      [ "INS-GUANTES-S", "Guantes de nitrilo talla S (caja de 100)", insumo, 0, 24_000, 6, 40 ],
      [ "INS-GUANTES-L", "Guantes de nitrilo talla L (caja de 100)", insumo, 0, 24_000, 6, 4 ],
      [ "INS-RESINA-A3", "Resina compuesta A3 (jeringa 4 g)", insumo, 0, 68_000, 4, 10 ],
      [ "INS-ADHESIVO", "Adhesivo dental universal 5 ml", insumo, 0, 95_000, 2, 4 ],
      [ "INS-ACIDO", "Ácido grabador 37 % (jeringa 3 ml)", insumo, 0, 18_000, 4, 12 ],
      [ "INS-ANESTESIA", "Anestesia lidocaína 2 % (caja de 50 cartuchos)", insumo, 0, 115_000, 2, 1 ],
      [ "INS-AGUJAS", "Agujas dentales cortas 30G (caja de 100)", insumo, 0, 38_000, 2, 5 ],
      [ "INS-ALGODON", "Rollos de algodón (paquete de 500)", insumo, 0, 14_000, 4, 20 ],
      [ "INS-GASAS", "Gasas estériles 5×5 (paquete de 200)", insumo, 0, 16_500, 4, 15 ],
      [ "INS-BABEROS", "Baberos desechables (paquete de 125)", insumo, 0, 21_000, 3, 12 ],
      [ "INS-VASOS", "Vasos desechables 5 oz (paquete de 100)", insumo, 0, 6_500, 5, 25 ],
      [ "INS-FRESAS", "Fresas de diamante surtidas (juego de 10)", insumo, 0, 45_000, 2, 6 ],
      [ "INS-MATRICES", "Bandas matriz metálicas (paquete de 12)", insumo, 0, 22_000, 2, 1 ],
      [ "INS-CUNAS", "Cuñas de madera (paquete de 100)", insumo, 0, 13_000, 2, 6 ],
      [ "INS-IONOMERO", "Ionómero de vidrio (kit)", insumo, 0, 135_000, 1, 2 ],
      [ "INS-DESINF", "Desinfectante de superficies 1 litro", insumo, 0, 28_000, 3, 10 ],
      [ "INS-BOLSAS-EST", "Bolsas de esterilización (caja de 200)", insumo, 0, 33_000, 2, 5 ],
      [ "INS-FLUOR", "Barniz de flúor (caja de 50 dosis)", insumo, 0, 98_000, 1, 3 ]
    ]

    productos = catalogo.to_h do |codigo, nombre, categoria, precio, costo, minimo, inicial|
      producto = Producto.find_or_initialize_by(codigo: codigo)
      producto.update!(nombre: nombre, categoria: categoria, unidad: "UND", precio_centavos: precio, tipo_isv: "g15",
                       stock_minimo_milesimas: minimo * 1_000)
      unless Existencia.exists?(bodega: bodega, producto: producto)
        Inventario::Kardex.registrar!(bodega: bodega, producto: producto, tipo: :compra,
                                      cantidad_milesimas: inicial * 1_000, costo_unit_centavos: costo,
                                      referencia: "F-001-001-01-00004521", usuario: asistente,
                                      proveedor: "Depósito Dental del Norte (demo)")
      end
      [ codigo, producto ]
    end

    # Servicios (sin stock) y su receta. Tarifa: ver el encabezado (exentos los clínicos, 15 % el estético).: lo que gasta una unidad del servicio, en milésimas de la unidad del insumo
    # (una caja de 100 guantes: 2 pares = 4 guantes = 0.04 caja = 40).
    servicios = {
      "SRV-CONSULTA" => [ "Consulta y diagnóstico", 50_000, { "INS-GUANTES-M" => 20, "INS-MASCARILLA" => 20 } ],
      "SRV-LIMPIEZA" => [ "Limpieza dental (profilaxis)", 90_000,
                          { "INS-GUANTES-M" => 40, "INS-BROCHA-PROF" => 10, "INS-PASTA-PROF" => 20,
                            "INS-MASCARILLA" => 20, "INS-EYECTOR" => 10 } ],
      "SRV-RESINA" => [ "Restauración con resina", 150_000,
                        { "INS-GUANTES-M" => 40, "INS-RESINA-A2" => 250, "INS-MASCARILLA" => 20, "INS-EYECTOR" => 10 } ],
      "SRV-BLANQUEAMIENTO" => [ "Blanqueamiento dental (estético)", 350_000,
                                { "INS-GUANTES-M" => 40, "INS-MASCARILLA" => 20, "INS-EYECTOR" => 20 }, "g15" ]
    }.to_h do |codigo, (nombre, precio, receta, isv)|
      servicio = Producto.find_or_initialize_by(codigo: codigo)
      servicio.update!(nombre: nombre, categoria: "Servicios", unidad: "UND", precio_centavos: precio,
                       tipo_isv: isv || "exento", servicio: true, stock_minimo_milesimas: 0)
      RecetaItem.reemplazar!(servicio, receta.map { |insumo, milesimas| { insumo: productos.fetch(insumo), cantidad_milesimas: milesimas } })
      [ codigo, servicio ]
    end

    # La compra del mes, con varias líneas y la foto de la factura del proveedor (una sola vez).
    unless Compra.exists?
      foto = Rails.root.join("db/seeds/archivos/factura_proveedor_demo.jpg")
      compra = Inventario::Compra.new(
        bodegas: Bodega.where(id: bodega.id), usuario: asistente, bodega_id: bodega.id,
        proveedor: "Depósito Dental del Norte (demo)", referencia: "000-001-01-00004610",
        nota: "Pedido mensual de insumos",
        foto: ActionDispatch::Http::UploadedFile.new(tempfile: File.open(foto, "rb"), filename: foto.basename.to_s,
                                                    type: "image/jpeg"),
        lineas: [ [ "INS-GUANTES-M", "10", "245.00" ], [ "INS-RESINA-A2", "2", "690.00" ],
                  [ "INS-MASCARILLA", "10", "95.00" ], [ "INS-BROCHA-PROF", "3", "420.00" ] ]
                  .each_with_index.to_h { |(codigo, cantidad, costo), i| [ i.to_s, { producto_id: productos.fetch(codigo).id.to_s, cantidad:, costo: } ] }
      )
      compra.guardar or raise "No se pudo registrar la compra demo: #{compra.errors.full_messages.to_sentence}"
    end

    # Lo que la asistente saca de bodega para el consultorio, en una sola orden (una sola vez).
    unless OrdenConsumo.exists?
      OrdenConsumo.registrar!(
        bodega: bodega, usuario: asistente, nota: "Reposición del consultorio: semana 1",
        lineas: { "INS-GUANTES-M" => 2, "INS-MASCARILLA" => 2, "INS-EYECTOR" => 1 }
                  .map { |codigo, unidades| { producto: productos.fetch(codigo), cantidad_milesimas: unidades * 1_000 } }
      )
    end

    # Ventas en recepción: higiene y servicios; cada factura resta del stock (los servicios, su receta).
    unless Factura.exists?
      sesion = caja.sesion_abierta || SesionCaja.abrir!(caja: caja, usuario: recepcion, fondo_inicial_centavos: 100_000)
      cobro = Ventas::Cobrar.new(sesion_caja: sesion, usuario: recepcion)
      todos = productos.merge(servicios)
      [ [ [ "SRV-LIMPIEZA", 1 ], [ "HIG-ENJ-500", 1 ], [ "HIG-CEP-SUAVE", 1 ] ],
        [ [ "SRV-CONSULTA", 1 ], [ "HIG-INTERDENT", 1 ], [ "HIG-HILO", 2 ] ],
        [ [ "SRV-RESINA", 2 ], [ "HIG-PASTA-SENS", 1 ] ],
        [ [ "SRV-LIMPIEZA", 1 ], [ "HIG-CEP-ORTO", 2 ], [ "HIG-ENJ-500", 1 ] ],
        [ [ "SRV-BLANQUEAMIENTO", 1 ], [ "SRV-CONSULTA", 1 ] ], # una factura con exento y 15 % separados
        [ [ "HIG-ENJ-500", 10 ] ] ].each_with_index do |venta_lineas, i|
        lineas = venta_lineas.map do |codigo, unidades|
          { producto: todos.fetch(codigo), cantidad_milesimas: unidades * 1_000, descuento_centavos: 0 }
        end
        cobro.cobrar!(lineas: lineas, forma: i.even? ? :efectivo : :tarjeta,
                      efectivo_recibido_centavos: (500_000 if i.even?), referencia: ("POS-#{1000 + i}" if i.odd?),
                      token_cobro: SecureRandom.hex(16))
      end
    end
  end

  puts <<~TEXTO

    Clínica dental demo (contraseña: #{clave})
      doctor@clinica.test      admin      · todo: catálogo, compras, reportes, usuarios
      recepcion@clinica.test   cajero     · factura servicios e higiene en la caja Recepción
      asistente@clinica.test   bodeguero  · compras con foto y órdenes de consumo de insumos
  TEXTO
end
