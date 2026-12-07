# Datos de demostración (idempotente: se puede correr varias veces).
#   bin/rails db:seed
#   bin/rails runner db/seeds/rendimiento.rb   # 5,000 productos para la prueba de rendimiento
#   bin/rails runner db/seeds/clinica_dental.rb # demo de clínica dental (insumos + higiene)
#
# Contraseña de todos los usuarios demo: SEED_PASSWORD (por defecto "demo-504-demo").
#
# En producción NO se cargan (usuarios con contraseña conocida y empresas falsas), salvo que se pida a
# propósito con SEED_DEMO=1 (p. ej. un servidor de demostración): SEED_DEMO=1 bin/rails db:seed
if Rails.env.production? && ENV["SEED_DEMO"] != "1"
  puts "db:seed: en producción los datos de demostración no se cargan (para cargarlos a propósito: SEED_DEMO=1)."
  return
end

CLAVE_DEMO = ENV.fetch("SEED_PASSWORD", "demo-504-demo")
HOY = Time.now.in_time_zone("America/Tegucigalpa").to_date

def usuario!(email, nombre, plataforma: false)
  Usuario.find_or_initialize_by(email: email).tap do |usuario|
    usuario.nombre = nombre
    usuario.plataforma = plataforma
    usuario.activo = true
    usuario.password = CLAVE_DEMO if usuario.new_record?
    usuario.save!
  end
end

def membresia!(usuario, empresa, rol, tienda: nil)
  Membresia.find_or_initialize_by(usuario: usuario, empresa: empresa).tap do |membresia|
    membresia.update!(rol: rol, tienda_id: tienda&.id, activa: true)
  end
end

def cai!(caja, tipo, cai:, rango_final:, fecha_limite:)
  CaiRango.find_or_initialize_by(caja: caja, tipo_documento: tipo, cai: cai).tap do |rango|
    rango.update!(rango_inicial: 1, rango_final: rango_final, fecha_limite: fecha_limite, activo: true)
  end
  SerieDocumento.find_or_create_by!(caja: caja, tipo_documento: tipo)
end

# CAI con el formato del SAR (6 grupos hexadecimales), distinto por caja y tipo.
def cai_demo(*partes)
  hex = Digest::SHA256.hexdigest(partes.join("-")).upcase
  [ hex[0, 6], hex[6, 6], hex[12, 6], hex[18, 6], hex[24, 6], hex[30, 2] ].join("-")
end

ActsAsTenant.without_tenant do
  # ---------- Plataforma ----------
  plataforma = usuario!("plataforma@demo.test", "Paula Plataforma", plataforma: true)

  # ---------- Empresa principal ----------
  principal = Empresa.find_or_initialize_by(rtn: "08019012345678")
  principal.update!(razon_social: "Comercial La Principal, S. de R.L.", nombre_comercial: "Pulpería La Principal",
                    direccion: "Col. Palmira, Ave. República de Chile, Tegucigalpa M.D.C.",
                    telefono: "2222-3333", email: "facturas@laprincipal.hn", activa: true)

  ActsAsTenant.with_tenant(principal) do
    centro = Tienda.find_or_initialize_by(establecimiento: "000")
    centro.update!(nombre: "Tienda Centro", direccion: "Col. Palmira, Tegucigalpa M.D.C.", telefono: "2222-3333",
                   plan: "total", modulos: { "inventario" => true, "reportes" => true })
    norte = Tienda.find_or_initialize_by(establecimiento: "001")
    norte.update!(nombre: "Tienda Norte", direccion: "Col. Kennedy, Tegucigalpa M.D.C.", telefono: "2222-4444",
                  plan: "pro", modulos: { "inventario" => true })

    bodega_centro = Bodega.find_or_create_by!(tienda: centro, nombre: "Bodega Centro")
    bodega_norte = Bodega.find_or_create_by!(tienda: norte, nombre: "Bodega Norte")

    cajas = [
      [ centro, "001", "Caja 1", bodega_centro ],
      [ centro, "002", "Caja 2", bodega_centro ],
      [ norte, "001", "Caja Norte", bodega_norte ]
    ].map do |tienda, punto, nombre, bodega|
      Caja.find_or_initialize_by(tienda: tienda, punto_emision: punto).tap { |caja| caja.update!(nombre: nombre, bodega: bodega) }
    end

    cajas.each_with_index do |caja, i|
      # La Caja 2 tiene su rango de facturas por vencer (< 30 días y < 500 disponibles) para ver el aviso.
      # Las notas de crédito (06) llevan 1,000 números: con menos de CaiRango::DISPONIBLES_AVISO (500) el panel avisaría
      # "por vencer" desde el primer día.
      por_vencer = i == 1
      cai!(caja, "01", cai: cai_demo(principal.rtn, caja.id, "01"), rango_final: por_vencer ? 400 : 5_000,
                       fecha_limite: por_vencer ? HOY + 20 : HOY + 300)
      cai!(caja, "06", cai: cai_demo(principal.rtn, caja.id, "06"), rango_final: 1_000, fecha_limite: HOY + 300)
    end

    # 40 productos: exentos, ISV 15 % y 18 %; algunos por libra. Precio con ISV incluido.
    # La tarifa de cada uno sigue la Ley del ISV vigente (docs/SAR.md, "Exenciones y tarifas del ISV"): exentos los de la
    # canasta básica del Anexo I (Acuerdo Ejecutivo 005-2014, numeral al lado), 18 % la cerveza, el aguardiente y los
    # cigarrillos (Art. 6), y 15 % lo que no está en la lista: aceite, salsas, enlatados, consomé, gaseosas, agua en
    # botella de 1 L, jabón, papel higiénico, artículos de cuidado personal y boquitas.
    catalogo = [
      # codigo, nombre, categoria, unidad, precio, costo, isv
      [ "7421000100011", "Arroz Progreso 1 lb", "Granos", "UND", 2150, 1700, "exento" ],          # Anexo I 146-152
      [ "FRIJOL-LB", "Frijol rojo", "Granos", "LB", 2800, 2000, "exento" ],
      [ "MAIZ-LB", "Maíz blanco", "Granos", "LB", 900, 600, "exento" ],
      [ "AZUCAR-LB", "Azúcar morena", "Granos", "LB", 1300, 950, "exento" ],
      [ "QUESO-LB", "Queso seco", "Lácteos", "LB", 6500, 5000, "exento" ],
      [ "CUAJADA-LB", "Cuajada fresca", "Lácteos", "LB", 5500, 4200, "exento" ],
      [ "7421000100028", "Leche Sula 1 L", "Lácteos", "UND", 3200, 2600, "exento" ],
      [ "7421000100035", "Huevos (cartón de 30)", "Lácteos", "UND", 13500, 11000, "exento" ],
      [ "7421000100042", "Tortillas (paquete de 10)", "Panadería", "UND", 2000, 1400, "exento" ],
      [ "7421000100059", "Pan blanco Bimbo", "Panadería", "UND", 4500, 3600, "exento" ],            # Anexo I 179
      [ "7421000100066", "Manteca Clover 1 lb", "Abarrotes", "UND", 4200, 3400, "exento" ],         # Anexo I 159-160
      [ "7421000100073", "Aceite Mazola 900 ml", "Abarrotes", "UND", 9800, 8000, "g15" ],
      [ "7421000100080", "Café molido Maya 200 g", "Abarrotes", "UND", 7500, 6000, "exento" ],      # Anexo I 136
      [ "7421000100097", "Sal Diamante 1 lb", "Abarrotes", "UND", 800, 550, "exento" ],
      [ "7421000100103", "Harina de maíz Maseca 2 lb", "Abarrotes", "UND", 3800, 3000, "exento" ], # Anexo I 156
      [ "7421000100110", "Espagueti Roma 200 g", "Abarrotes", "UND", 1500, 1100, "exento" ],        # Anexo I 172
      [ "7421000100127", "Salsa de tomate Naturas", "Abarrotes", "UND", 1800, 1350, "g15" ],
      [ "7421000100134", "Sardinas Calvo", "Abarrotes", "UND", 3500, 2800, "g15" ],
      [ "7421000100141", "Frijoles Ducal molidos", "Abarrotes", "UND", 2500, 1900, "g15" ],
      [ "7421000100158", "Consomé Malher", "Abarrotes", "UND", 500, 350, "g15" ],
      [ "7421000100165", "Coca-Cola 600 ml", "Bebidas", "UND", 2500, 1900, "g15" ],
      [ "7421000100172", "Coca-Cola 2 L", "Bebidas", "UND", 5000, 4000, "g15" ],
      [ "7421000100189", "Agua Azul 1 L", "Bebidas", "UND", 1500, 1000, "g15" ],
      [ "7421000100196", "Jugo de naranja Sula 1 L", "Bebidas", "UND", 2200, 1700, "exento" ],     # Anexo I 215
      [ "7421000100202", "Cerveza Salva Vida 355 ml", "Bebidas alcohólicas", "UND", 3000, 2200, "g18" ],
      [ "7421000100219", "Cerveza Imperial 355 ml", "Bebidas alcohólicas", "UND", 3000, 2200, "g18" ],
      [ "7421000100226", "Cerveza Barena 355 ml", "Bebidas alcohólicas", "UND", 3200, 2400, "g18" ],
      [ "7421000100233", "Aguardiente Yuscarán 375 ml", "Bebidas alcohólicas", "UND", 9000, 7000, "g18" ],
      [ "7421000100240", "Cigarros Belmont (cajetilla)", "Tabaco", "UND", 7000, 5800, "g18" ],
      [ "7421000100257", "Jabón Xtra 1 kg", "Limpieza", "UND", 6500, 5200, "g15" ],
      [ "7421000100264", "Cloro Magia Blanca 1 L", "Limpieza", "UND", 2800, 2100, "exento" ],      # Anexo I 243
      [ "7421000100271", "Papel higiénico Scott (4)", "Limpieza", "UND", 4800, 3800, "g15" ],
      [ "7421000100288", "Pasta dental Colgate", "Cuidado personal", "UND", 3900, 3000, "g15" ],
      [ "7421000100295", "Jabón de baño Protex", "Cuidado personal", "UND", 2300, 1700, "g15" ],
      [ "7421000100301", "Champú Sedal", "Cuidado personal", "UND", 6800, 5400, "g15" ],
      [ "7421000100318", "Churritos Diana", "Golosinas", "UND", 1000, 700, "g15" ],
      [ "7421000100325", "Galletas Chiky", "Golosinas", "UND", 1200, 850, "exento" ],               # Anexo I 178
      [ "TOMATE-LB", "Tomate", "Verduras", "LB", 1500, 1000, "exento" ],
      [ "CEBOLLA-LB", "Cebolla", "Verduras", "LB", 1800, 1200, "exento" ],
      [ "PLATANO-UND", "Plátano macho", "Verduras", "UND", 600, 400, "exento" ]
    ]
    catalogo.each do |codigo, nombre, categoria, unidad, precio, costo, isv|
      producto = Producto.find_or_initialize_by(codigo: codigo)
      producto.update!(nombre: nombre, categoria: categoria, unidad: unidad, precio_centavos: precio, tipo_isv: isv,
                       stock_minimo_milesimas: unidad == "LB" ? 20_000 : 10_000)
      [ bodega_centro, bodega_norte ].each do |bodega|
        next if Existencia.exists?(bodega: bodega, producto: producto)

        Inventario::Kardex.registrar!(bodega: bodega, producto: producto, tipo: :compra, cantidad_milesimas: 50_000,
                                      costo_unit_centavos: costo, referencia: "INVENTARIO INICIAL", usuario: nil,
                                      proveedor: "Carga inicial")
      end
    end

    # Un usuario por rol. Supervisor y cajero limitados a la Tienda Centro.
    membresia!(usuario!("admin@demo.test", "Ana Admin"), principal, "admin")
    membresia!(usuario!("supervisor@demo.test", "Sergio Supervisor"), principal, "supervisor", tienda: centro)
    membresia!(usuario!("cajero@demo.test", "María Cajera"), principal, "cajero", tienda: centro)
    membresia!(usuario!("bodeguero@demo.test", "Bruno Bodeguero"), principal, "bodeguero")
  end

  # ---------- Segunda empresa (pequeña) ----------
  segunda = Empresa.find_or_initialize_by(rtn: "05019005123456")
  segunda.update!(razon_social: "Ferretería La Segunda, S. de R.L.", nombre_comercial: "Ferretería La Segunda",
                  direccion: "Barrio Guamilito, San Pedro Sula", telefono: "2550-1122", email: "ventas@lasegunda.hn",
                  activa: true)

  ActsAsTenant.with_tenant(segunda) do
    tienda = Tienda.find_or_initialize_by(establecimiento: "000")
    tienda.update!(nombre: "Ferretería Guamilito", direccion: "Barrio Guamilito, San Pedro Sula", telefono: "2550-1122")
    bodega = Bodega.find_or_create_by!(tienda: tienda, nombre: "Bodega Guamilito")
    caja = Caja.find_or_initialize_by(tienda: tienda, punto_emision: "001")
    caja.update!(nombre: "Caja Guamilito", bodega: bodega)
    cai!(caja, "01", cai: cai_demo(segunda.rtn, caja.id, "01"), rango_final: 2_000, fecha_limite: HOY + 300)
    cai!(caja, "06", cai: cai_demo(segunda.rtn, caja.id, "06"), rango_final: 1_000, fecha_limite: HOY + 300)

    [ [ "CLAVO-2", "Clavo de 2 pulgadas", "LB", 3500, 2500, "g15" ],
      [ "MARTILLO-16", "Martillo 16 oz", "UND", 18000, 13000, "g15" ],
      [ "CEMENTO-42", "Cemento gris 42.5 kg", "UND", 25000, 21000, "g15" ] ].each do |codigo, nombre, unidad, precio, costo, isv|
      producto = Producto.find_or_initialize_by(codigo: codigo)
      producto.update!(nombre: nombre, categoria: "Ferretería", unidad: unidad, precio_centavos: precio, tipo_isv: isv)
      next if Existencia.exists?(bodega: bodega, producto: producto)

      Inventario::Kardex.registrar!(bodega: bodega, producto: producto, tipo: :compra, cantidad_milesimas: 100_000,
                                    costo_unit_centavos: costo, referencia: "INVENTARIO INICIAL", usuario: nil)
    end

    membresia!(usuario!("cajero@segunda.test", "Carla Cajera"), segunda, "cajero")
  end

  # ---------- Dueño con membresía en las dos empresas ----------
  dueno = usuario!("dueno@demo.test", "Diego Dueño")
  membresia!(dueno, principal, "admin")
  membresia!(dueno, segunda, "admin")

  puts <<~TEXTO

    Usuarios demo (contraseña: #{CLAVE_DEMO})
      #{plataforma.email.ljust(24)} plataforma (consola, sin empresa)
      admin@demo.test          admin       · #{principal.nombre_visible}
      supervisor@demo.test     supervisor  · #{principal.nombre_visible} (Tienda Centro)
      cajero@demo.test         cajero      · #{principal.nombre_visible} (Tienda Centro)
      bodeguero@demo.test      bodeguero   · #{principal.nombre_visible}
      dueno@demo.test          admin en las dos empresas (escoge empresa al entrar)
      cajero@segunda.test      cajero      · #{segunda.nombre_visible}
  TEXTO
end
