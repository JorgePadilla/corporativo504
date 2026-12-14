# La clínica dental de demostración: catálogo (higiene que se vende e insumos que se gastan), servicios con receta,
# una compra con foto, una orden de consumo y 6 ventas facturadas. La usan:
#   - db/seeds/clinica_dental.rb: desarrollo y el servidor del video (3 usuarios, CAI inventado con forma real);
#   - bin/rails demo:clinica (lib/tasks/demo.rake): la cuenta de prueba en producción (un solo admin y un CAI que dice
#     DEMO-SIN-VALOR-FISCAL, para que ninguna factura impresa pase por real).
#
# Idempotente: se puede correr varias veces (find_or_initialize_by y bloques "una sola vez" dentro del tenant).
#
# ISV (docs/SAR.md, "Exenciones y tarifas del ISV"): los servicios odontológicos van exentos como "demás servicios
# médicos, de diagnóstico y quirúrgicos" (Ley del ISV Art. 15 d; Acuerdo 424-2018 Art. 1 num. 8). Es la lectura
# razonable, pero ninguna norma nombra la odontología: confirmarlo con el contador o con una consulta al SAR. El
# blanqueamiento es estético y va al 15 % (la exención excluye "los servicios de tratamiento de belleza estética").
# Los productos de higiene bucal van al 15 %: pasta, cepillos, hilo y enjuague no están en el Anexo I.
class Demo::ClinicaDental
  VENTA = "Higiene (venta)"
  INSUMO = "Insumos clínicos"

  # codigo, nombre, categoria, precio (con ISV), costo, stock mínimo, compra inicial (unidades)
  CATALOGO = [
    [ "HIG-CEP-SUAVE", "Cepillo dental suave", VENTA, 6_500, 3_800, 10, 60 ],
    [ "HIG-CEP-ORTO", "Cepillo de ortodoncia", VENTA, 9_500, 5_500, 5, 24 ],
    [ "HIG-INTERDENT", "Cepillos interdentales (paquete de 6)", VENTA, 14_500, 8_900, 6, 30 ],
    [ "HIG-ENJ-500", "Enjuague bucal 500 ml", VENTA, 16_500, 10_200, 10, 48 ],
    [ "HIG-PASTA-SENS", "Pasta dental para sensibilidad 100 g", VENTA, 12_000, 7_400, 10, 40 ],
    [ "HIG-HILO", "Hilo dental 50 m", VENTA, 7_500, 4_200, 8, 36 ],
    [ "INS-GUANTES-M", "Guantes de nitrilo talla M (caja de 100)", INSUMO, 0, 24_000, 10, 100 ],
    [ "INS-RESINA-A2", "Resina compuesta A2 (jeringa 4 g)", INSUMO, 0, 68_000, 4, 12 ],
    [ "INS-BROCHA-PROF", "Brocha de profilaxis (paquete de 100)", INSUMO, 0, 42_000, 2, 6 ],
    [ "INS-PASTA-PROF", "Pasta profiláctica (frasco 340 g)", INSUMO, 0, 35_000, 2, 8 ],
    [ "INS-MASCARILLA", "Mascarillas desechables (caja de 50)", INSUMO, 0, 9_500, 5, 30 ],
    [ "INS-EYECTOR", "Eyectores de saliva (bolsa de 100)", INSUMO, 0, 12_000, 3, 15 ],
    # Catálogo ampliado (30 más) para ver el inventario con volumen real. Algunos arrancan bajo el mínimo.
    [ "HIG-CEP-NINO", "Cepillo dental infantil", VENTA, 5_500, 3_100, 10, 40 ],
    [ "HIG-CEP-ELEC", "Cepillo eléctrico recargable", VENTA, 85_000, 58_000, 2, 6 ],
    [ "HIG-REPUESTO", "Repuestos para cepillo eléctrico (2 unidades)", VENTA, 32_000, 21_000, 3, 10 ],
    [ "HIG-PASTA-NINO", "Pasta dental infantil 75 g", VENTA, 9_000, 5_300, 8, 30 ],
    [ "HIG-PASTA-BLANQ", "Pasta dental blanqueadora 100 g", VENTA, 13_500, 8_200, 8, 24 ],
    [ "HIG-ENJ-NINO", "Enjuague bucal infantil 250 ml", VENTA, 11_000, 6_600, 6, 4 ],
    [ "HIG-HILO-CERA", "Hilo dental encerado con menta 50 m", VENTA, 8_500, 4_900, 8, 30 ],
    [ "HIG-IRRIGADOR", "Irrigador bucal portátil", VENTA, 120_000, 82_000, 1, 3 ],
    [ "HIG-LIMP-LENG", "Limpiador de lengua", VENTA, 4_500, 2_200, 6, 20 ],
    [ "HIG-PROT-ADH", "Adhesivo para prótesis dental 40 g", VENTA, 18_500, 11_800, 4, 3 ],
    [ "HIG-TAB-PROT", "Tabletas limpiadoras de prótesis (30)", VENTA, 15_000, 9_400, 4, 12 ],
    [ "HIG-CERA-ORTO", "Cera de ortodoncia", VENTA, 6_000, 3_000, 6, 25 ],
    [ "INS-GUANTES-S", "Guantes de nitrilo talla S (caja de 100)", INSUMO, 0, 24_000, 6, 40 ],
    [ "INS-GUANTES-L", "Guantes de nitrilo talla L (caja de 100)", INSUMO, 0, 24_000, 6, 4 ],
    [ "INS-RESINA-A3", "Resina compuesta A3 (jeringa 4 g)", INSUMO, 0, 68_000, 4, 10 ],
    [ "INS-ADHESIVO", "Adhesivo dental universal 5 ml", INSUMO, 0, 95_000, 2, 4 ],
    [ "INS-ACIDO", "Ácido grabador 37 % (jeringa 3 ml)", INSUMO, 0, 18_000, 4, 12 ],
    [ "INS-ANESTESIA", "Anestesia lidocaína 2 % (caja de 50 cartuchos)", INSUMO, 0, 115_000, 2, 1 ],
    [ "INS-AGUJAS", "Agujas dentales cortas 30G (caja de 100)", INSUMO, 0, 38_000, 2, 5 ],
    [ "INS-ALGODON", "Rollos de algodón (paquete de 500)", INSUMO, 0, 14_000, 4, 20 ],
    [ "INS-GASAS", "Gasas estériles 5×5 (paquete de 200)", INSUMO, 0, 16_500, 4, 15 ],
    [ "INS-BABEROS", "Baberos desechables (paquete de 125)", INSUMO, 0, 21_000, 3, 12 ],
    [ "INS-VASOS", "Vasos desechables 5 oz (paquete de 100)", INSUMO, 0, 6_500, 5, 25 ],
    [ "INS-FRESAS", "Fresas de diamante surtidas (juego de 10)", INSUMO, 0, 45_000, 2, 6 ],
    [ "INS-MATRICES", "Bandas matriz metálicas (paquete de 12)", INSUMO, 0, 22_000, 2, 1 ],
    [ "INS-CUNAS", "Cuñas de madera (paquete de 100)", INSUMO, 0, 13_000, 2, 6 ],
    [ "INS-IONOMERO", "Ionómero de vidrio (kit)", INSUMO, 0, 135_000, 1, 2 ],
    [ "INS-DESINF", "Desinfectante de superficies 1 litro", INSUMO, 0, 28_000, 3, 10 ],
    [ "INS-BOLSAS-EST", "Bolsas de esterilización (caja de 200)", INSUMO, 0, 33_000, 2, 5 ],
    [ "INS-FLUOR", "Barniz de flúor (caja de 50 dosis)", INSUMO, 0, 98_000, 1, 3 ]
  ].freeze

  # Servicios (sin stock) y su receta: lo que gasta una unidad del servicio, en milésimas de la unidad del insumo
  # (una caja de 100 guantes: 2 pares = 4 guantes = 0.04 caja = 40). Tarifa: exentos los clínicos, 15 % el estético.
  SERVICIOS = {
    "SRV-CONSULTA" => [ "Consulta y diagnóstico", 50_000, { "INS-GUANTES-M" => 20, "INS-MASCARILLA" => 20 } ],
    "SRV-LIMPIEZA" => [ "Limpieza dental (profilaxis)", 90_000,
                        { "INS-GUANTES-M" => 40, "INS-BROCHA-PROF" => 10, "INS-PASTA-PROF" => 20,
                          "INS-MASCARILLA" => 20, "INS-EYECTOR" => 10 } ],
    "SRV-RESINA" => [ "Restauración con resina", 150_000,
                      { "INS-GUANTES-M" => 40, "INS-RESINA-A2" => 250, "INS-MASCARILLA" => 20, "INS-EYECTOR" => 10 } ],
    "SRV-BLANQUEAMIENTO" => [ "Blanqueamiento dental (estético)", 350_000,
                              { "INS-GUANTES-M" => 40, "INS-MASCARILLA" => 20, "INS-EYECTOR" => 20 }, "g15" ]
  }.freeze

  # Ventas en recepción: higiene y servicios en la misma factura; la quinta lleva exento y 15 % separados.
  VENTAS = [
    [ [ "SRV-LIMPIEZA", 1 ], [ "HIG-ENJ-500", 1 ], [ "HIG-CEP-SUAVE", 1 ] ],
    [ [ "SRV-CONSULTA", 1 ], [ "HIG-INTERDENT", 1 ], [ "HIG-HILO", 2 ] ],
    [ [ "SRV-RESINA", 2 ], [ "HIG-PASTA-SENS", 1 ] ],
    [ [ "SRV-LIMPIEZA", 1 ], [ "HIG-CEP-ORTO", 2 ], [ "HIG-ENJ-500", 1 ] ],
    [ [ "SRV-BLANQUEAMIENTO", 1 ], [ "SRV-CONSULTA", 1 ] ],
    [ [ "HIG-ENJ-500", 10 ] ]
  ].freeze

  PROVEEDOR = "Depósito Dental del Norte (demo)"
  FOTO_PROVEEDOR = "db/seeds/archivos/factura_proveedor_demo.jpg"

  # La cuenta de prueba de producción (bin/rails demo:clinica): RTN y CAI que se ven inventados a simple vista.
  RTN_PRUEBA = "00000000000504"
  CAI_PRUEBA = "DEMO-SIN-VALOR-FISCAL"
  NOMBRE_PRUEBA = "Clínica Dental (demo)"

  class CorreoOcupado < StandardError; end

  # Un solo usuario (admin) con la contraseña que escribió quien corre la tarea; no se manda ningún correo.
  # Volver a correrla con el mismo correo le cambia la contraseña y no duplica nada.
  def self.cuenta_de_prueba!(email:, nombre:, clave:)
    Usuario.transaction do
      usuario = Usuario.find_or_initialize_by(email: email.to_s.strip.downcase)
      revisar_correo!(usuario)
      usuario.update!(nombre: nombre, activo: true, password: clave)
      new(empresa: { rtn: RTN_PRUEBA, razon_social: NOMBRE_PRUEBA, nombre_comercial: NOMBRE_PRUEBA,
                     direccion: "Dirección de demostración, Honduras", telefono: "0000-0000", email: usuario.email },
          tienda: { nombre: "Clínica", direccion: "Dirección de demostración, Honduras", telefono: "0000-0000" },
          usuarios: { usuario => "admin" }, cai: CAI_PRUEBA).cargar!
    end
  end

  def self.revisar_correo!(usuario)
    return if usuario.new_record?
    raise CorreoOcupado, "#{usuario.email} es un usuario plataforma." if usuario.plataforma?

    otras = usuario.membresias.joins(:empresa).where.not(empresas: { rtn: RTN_PRUEBA })
    raise CorreoOcupado, "#{usuario.email} ya pertenece a otra empresa." if otras.exists?
  end
  private_class_method :revisar_correo!

  # empresa:  atributos de la empresa; el rtn la identifica (14 dígitos).
  # tienda:   atributos de la tienda 000 (nombre, direccion, telefono).
  # usuarios: { usuario => rol } ya guardados. Compra y consumo van a nombre del bodeguero, las ventas del cajero;
  #           sin ellos, del admin.
  # cai:      texto del CAI para 01 y 06; sin él se inventa uno con la forma del SAR a partir del RTN.
  def initialize(empresa:, tienda:, usuarios:, cai: nil, hoy: Time.now.in_time_zone("America/Tegucigalpa").to_date)
    @atributos_empresa = empresa
    @atributos_tienda = tienda
    @usuarios = usuarios
    @cai = cai
    @hoy = hoy
  end

  def cargar!
    ActsAsTenant.without_tenant do # sin_tenant: Empresa no es tenant; se busca por RTN antes de fijarla
      empresa = Empresa.find_or_initialize_by(rtn: @atributos_empresa.fetch(:rtn))
      empresa.update!(@atributos_empresa.merge(activa: true))
      ActsAsTenant.with_tenant(empresa) { cargar_en(empresa) }
      empresa
    end
  end

  private
    def con_rol(rol) = @usuarios.key(rol) || @usuarios.key("admin") || raise(ArgumentError, "Falta un usuario admin")

    def cargar_en(empresa)
      tienda = Tienda.find_or_initialize_by(establecimiento: "000")
      tienda.update!(@atributos_tienda.merge(plan: "total", modulos: (tienda.modulos || {}).merge("inventario" => true, "reportes" => true)))
      bodega = Bodega.find_or_create_by!(tienda: tienda, nombre: "Bodega de la clínica")
      caja = Caja.find_or_initialize_by(tienda: tienda, punto_emision: "001")
      caja.update!(nombre: "Recepción", bodega: bodega)
      autorizar(caja, empresa)

      @usuarios.each do |usuario, rol|
        Membresia.find_or_initialize_by(usuario: usuario, empresa: empresa).update!(rol: rol, tienda_id: nil, activa: true)
      end

      productos = cargar_catalogo(bodega)
      servicios = cargar_servicios(productos)
      registrar_compra(bodega, productos) unless Compra.exists?
      registrar_consumo(bodega, productos) unless OrdenConsumo.exists?
      facturar(caja, productos.merge(servicios)) unless Factura.exists?
    end

    def autorizar(caja, empresa)
      { "01" => 2_000, "06" => 1_000 }.each do |tipo, final|
        cai = @cai || cai_inventado(empresa, tipo)
        CaiRango.find_or_initialize_by(caja: caja, tipo_documento: tipo, cai: cai)
                .update!(rango_inicial: 1, rango_final: final, fecha_limite: @hoy + 300, activo: true)
        SerieDocumento.find_or_create_by!(caja: caja, tipo_documento: tipo)
      end
    end

    def cai_inventado(empresa, tipo)
      hex = Digest::SHA256.hexdigest("clinica-#{empresa.rtn}-#{tipo}").upcase
      [ hex[0, 6], hex[6, 6], hex[12, 6], hex[18, 6], hex[24, 6], hex[30, 2] ].join("-")
    end

    def cargar_catalogo(bodega)
      CATALOGO.to_h do |codigo, nombre, categoria, precio, costo, minimo, inicial|
        producto = Producto.find_or_initialize_by(codigo: codigo)
        producto.update!(nombre: nombre, categoria: categoria, unidad: "UND", precio_centavos: precio, tipo_isv: "g15",
                         stock_minimo_milesimas: minimo * 1_000)
        unless Existencia.exists?(bodega: bodega, producto: producto)
          Inventario::Kardex.registrar!(bodega: bodega, producto: producto, tipo: :compra,
                                        cantidad_milesimas: inicial * 1_000, costo_unit_centavos: costo,
                                        referencia: "F-001-001-01-00004521", usuario: con_rol("bodeguero"),
                                        proveedor: PROVEEDOR)
        end
        [ codigo, producto ]
      end
    end

    def cargar_servicios(productos)
      SERVICIOS.to_h do |codigo, (nombre, precio, receta, isv)|
        servicio = Producto.find_or_initialize_by(codigo: codigo)
        servicio.update!(nombre: nombre, categoria: "Servicios", unidad: "UND", precio_centavos: precio,
                         tipo_isv: isv || "exento", servicio: true, stock_minimo_milesimas: 0)
        RecetaItem.reemplazar!(servicio, receta.map { |insumo, milesimas| { insumo: productos.fetch(insumo), cantidad_milesimas: milesimas } })
        [ codigo, servicio ]
      end
    end

    # La compra del mes, con varias líneas y la foto de la factura del proveedor.
    def registrar_compra(bodega, productos)
      foto = Rails.root.join(FOTO_PROVEEDOR)
      compra = Inventario::Compra.new(
        bodegas: Bodega.where(id: bodega.id), usuario: con_rol("bodeguero"), bodega_id: bodega.id,
        proveedor: PROVEEDOR, referencia: "000-001-01-00004610", nota: "Pedido mensual de insumos",
        foto: ActionDispatch::Http::UploadedFile.new(tempfile: File.open(foto, "rb"), filename: foto.basename.to_s,
                                                    type: "image/jpeg"),
        lineas: [ [ "INS-GUANTES-M", "10", "245.00" ], [ "INS-RESINA-A2", "2", "690.00" ],
                  [ "INS-MASCARILLA", "10", "95.00" ], [ "INS-BROCHA-PROF", "3", "420.00" ] ]
                  .each_with_index.to_h { |(codigo, cantidad, costo), i| [ i.to_s, { producto_id: productos.fetch(codigo).id.to_s, cantidad:, costo: } ] }
      )
      compra.guardar or raise "No se pudo registrar la compra demo: #{compra.errors.full_messages.to_sentence}"
    end

    # Lo que la asistente saca de bodega para el consultorio, en una sola orden.
    def registrar_consumo(bodega, productos)
      OrdenConsumo.registrar!(
        bodega: bodega, usuario: con_rol("bodeguero"), nota: "Reposición del consultorio: semana 1",
        lineas: { "INS-GUANTES-M" => 2, "INS-MASCARILLA" => 2, "INS-EYECTOR" => 1 }
                  .map { |codigo, unidades| { producto: productos.fetch(codigo), cantidad_milesimas: unidades * 1_000 } }
      )
    end

    # Cada factura resta del stock (los servicios, su receta). La caja queda abierta para que se pueda cerrar.
    def facturar(caja, todos)
      cajero = con_rol("cajero")
      sesion = caja.sesion_abierta || SesionCaja.abrir!(caja: caja, usuario: cajero, fondo_inicial_centavos: 100_000)
      cobro = Ventas::Cobrar.new(sesion_caja: sesion, usuario: cajero)
      VENTAS.each_with_index do |venta_lineas, i|
        lineas = venta_lineas.map do |codigo, unidades|
          { producto: todos.fetch(codigo), cantidad_milesimas: unidades * 1_000, descuento_centavos: 0 }
        end
        cobro.cobrar!(lineas: lineas, forma: i.even? ? :efectivo : :tarjeta,
                      efectivo_recibido_centavos: (500_000 if i.even?), referencia: ("POS-#{1000 + i}" if i.odd?),
                      token_cobro: SecureRandom.hex(16))
      end
    end
end
