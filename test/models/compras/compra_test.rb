require "test_helper"

# Inventario::Compra: la factura del proveedor completa en una transacción (Compra + un movimiento de kardex por
# línea), con la foto validada por su contenido.
class ComprasCompraTest < ActiveSupport::TestCase
  include InventarioPruebasHelper
  include ComprasPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @centro = bodegas(:centro)
    @arroz = productos(:arroz)     # UND, costo 17.00
    @cerveza = productos(:cerveza) # UND, costo 22.00
    @frijol = productos(:frijol)   # LB, costo 20.00
    @usuario = usuarios(:bodeguero)
  end

  test "tres líneas crean una sola compra, tres movimientos con compra_id y el total al centavo" do
    compra = nil
    assert_cambian(1, 3) do
      compra = guardar!(lineas: [ [ @arroz, "10", "18.00" ], [ @cerveza, "24", "22.35" ], [ @frijol, "1.5", "0.33" ] ],
                        referencia: "F-001-778", nota: "Pedido semanal")
    end

    registro = compra.registro
    sin_tenant do
      movimientos = MovimientoInventario.where(compra_id: registro.id).order(:id).to_a
      assert_equal 3, movimientos.size
      assert movimientos.all?(&:tipo_compra?)
      assert_equal [ 10_000, 24_000, 1_500 ], movimientos.map(&:cantidad_milesimas)
      assert_equal [ 1_800, 2_235, 33 ], movimientos.map(&:costo_unit_centavos)
      assert_equal [ "F-001-778" ], movimientos.map(&:referencia).uniq
      assert_equal [ "Dental Depot" ], movimientos.map(&:proveedor).uniq
      assert_equal [ @usuario.id ], movimientos.map(&:usuario_id).uniq
    end
    # 10 × 18.00 = 180.00; 24 × 22.35 = 536.40; 1.5 × 0.33 = 0.495 → 0.50 (medio centavo hacia arriba)
    assert_equal 18_000 + 53_640 + 50, registro.total_centavos
    assert_equal [ @centro.id, @usuario.id, "Dental Depot", "F-001-778", "Pedido semanal" ],
                 [ registro.bodega_id, registro.usuario_id, registro.proveedor, registro.referencia, registro.nota ]
    assert_equal 1_500, existencia(@centro, @frijol)
  end

  test "si una línea es inválida no queda compra, ni movimientos, ni foto" do
    compra = nil
    assert_cambian(0, 0, archivos: 0) do
      compra = formulario(lineas: [ [ @arroz, "10", "18.00" ], [ @cerveza, "abc", "22" ] ],
                          foto: archivo_compra("factura.png", "image/png"))
      assert_not compra.guardar
    end
    assert_empty compra.lineas.first.errors
    assert_includes compra.lineas.second.errors.full_messages.first, "Cantidad no es válida"
    assert_includes compra.errors.full_messages.first, "Línea 2: Cantidad no es válida"
    assert_equal 0, existencia(@centro, @arroz)
  end

  test "si el kardex rechaza una línea a media transacción se deshace todo, la foto incluida" do
    llamadas = 0
    original = Inventario::Kardex.method(:registrar!)
    falla_en_la_segunda = lambda do |**opciones|
      llamadas += 1
      raise Inventario::Kardex::BodegaInactiva, opciones[:bodega] if llamadas == 2

      original.call(**opciones)
    end

    compra = nil
    assert_cambian(0, 0, archivos: 0) do
      con_kardex_reemplazado(falla_en_la_segunda) do
        compra = formulario(lineas: [ [ @arroz, "10", "18.00" ], [ @cerveza, "5", "22" ], [ @frijol, "2", "20" ] ],
                            foto: archivo_compra("factura.png", "image/png"))
        assert_not compra.guardar
      end
    end
    assert_equal 2, llamadas
    assert_match(/Bodega Centro está inactiva/, compra.lineas.second.errors.full_messages.to_sentence)
    assert_match(/\ALínea 2: La bodega Bodega Centro está inactiva/, compra.errors.full_messages.first)
    assert_nil compra.registro
    assert_equal 0, existencia(@centro, @arroz)
    assert_equal 1_700, @arroz.reload.costo_centavos, "el costo promedio de la primera línea también se deshace"
  end

  test "un servicio se rechaza en el formulario y en el kardex" do
    servicio = con_tenant(@empresa) do
      Producto.create!(codigo: "LIMP-01", nombre: "Limpieza dental", unidad: "UND", precio_centavos: 80_000, tipo_isv: "exento",
                       servicio: true)
    end

    compra = nil
    assert_cambian(0, 0) do
      compra = formulario(lineas: [ [ @arroz, "1", "18" ], [ servicio, "1", "100" ] ])
      assert_not compra.guardar
    end
    assert_includes compra.lineas.second.errors.full_messages, "Producto es un servicio: no lleva inventario"

    assert_raises(Inventario::Kardex::SinStock) { kardex!(@centro, servicio, :compra, 1_000, costo_unit_centavos: 100) }
  end

  test "cantidad negativa, cero, decimal en UND o mal escrita y costo inválido se rechazan" do
    casos = {
      [ "-2", "18" ] => "Cantidad debe ser mayor que 0",
      [ "0", "18" ] => "Cantidad debe ser mayor que 0",
      [ "1,5", "18" ] => "Cantidad no es válida",
      [ "1.5", "18" ] => "Cantidad debe ser un número entero",
      [ "99999999999999999", "18" ] => "Cantidad es demasiado grande",
      [ "", "18" ] => "Cantidad no puede estar en blanco",
      [ "2", "17.555" ] => "Costo unitario no es un monto válido",
      [ "2", "-5" ] => "Costo unitario no es un monto válido",
      [ "2", "abc" ] => "Costo unitario no es un monto válido",
      [ "2", "" ] => "Costo unitario no puede estar en blanco",
      [ "2", "10,000,000" ] => "Costo unitario es demasiado grande"
    }
    assert_cambian(0, 0) do
      casos.each do |(cantidad, costo), mensaje|
        compra = formulario(lineas: [ [ @arroz, cantidad, costo ] ])
        assert_not compra.guardar, "#{cantidad.inspect} / #{costo.inspect} no debería guardarse"
        assert compra.lineas.first.errors.full_messages.any? { |m| m.start_with?(mensaje) },
               "#{cantidad.inspect} / #{costo.inspect}: #{compra.lineas.first.errors.full_messages}"
      end
    end
  end

  test "las filas vacías se ignoran y hace falta al menos una línea" do
    compra = formulario(lineas: [ [ "", "", "" ], [ "", " ", "" ] ])
    assert_not compra.guardar
    assert_includes compra.errors.full_messages, "Agregue al menos una línea con producto, cantidad y costo"

    compra = guardar!(lineas: [ [ "", "", "" ], [ @arroz, "3", "18" ], [ "", "", "" ] ])
    assert_equal 1, compra.lineas.size
    assert_equal 5_400, compra.registro.total_centavos
  end

  test "con dos líneas del mismo producto el costo promedio se recalcula línea por línea" do
    # arroz sin existencias: la primera línea fija 18.00; la segunda promedia (10 × 18.00 + 30 × 22.00) / 40 = 21.00
    guardar!(lineas: [ [ @arroz, "10", "18.00" ], [ @arroz, "30", "22.00" ] ])
    assert_equal 2_100, @arroz.reload.costo_centavos
    assert_equal 40_000, existencia(@centro, @arroz)

    # Medio centavo hacia arriba: (40 × 21.00 + 1 × 21.21) / 41 = 21.0051… → 21.01
    guardar!(lineas: [ [ @arroz, "1", "21.21" ] ], referencia: "F-2")
    assert_equal 2_101, @arroz.reload.costo_centavos
  end

  test "la foto de tipo o tamaño inválido se rechaza; JPG, PNG, WEBP y PDF pasan" do
    falsa = formulario(lineas: [ [ @arroz, "1", "18" ] ], foto: archivo_compra("falsa.jpg", "image/jpeg"))
    assert_cambian(0, 0) do
      assert_not falsa.guardar
    end
    assert_includes falsa.errors.full_messages.to_sentence, "Foto de la factura debe ser una imagen JPG, PNG o WEBP, o un PDF"

    html = formulario(lineas: [ [ @arroz, "1", "18" ] ],
                      foto: archivo_en_memoria("<html><script>alert(1)</script></html>", "factura.png", "image/png"))
    assert_not html.guardar
    svg = formulario(lineas: [ [ @arroz, "1", "18" ] ],
                     foto: archivo_en_memoria("<svg xmlns='http://www.w3.org/2000/svg'><script>alert(1)</script></svg>", "f.svg", "image/svg+xml"))
    assert_not svg.guardar

    # PNG verdadero pero de más de 10 MB
    grande = File.binread(Rails.root.join("test/fixtures/files/compras/factura.png")) + ("\0" * 10.megabytes)
    pesada = formulario(lineas: [ [ @arroz, "1", "18" ] ], foto: archivo_en_memoria(grande, "grande.png", "image/png"))
    assert_not pesada.guardar
    assert_includes pesada.errors.full_messages, "Foto de la factura pesa más de 10 MB"

    vacia = formulario(lineas: [ [ @arroz, "1", "18" ] ], foto: archivo_en_memoria("", "vacia.png", "image/png"))
    assert_not vacia.guardar
    assert_includes vacia.errors.full_messages, "Foto de la factura está vacía"

    texto = formulario(lineas: [ [ @arroz, "1", "18" ] ], foto: "no-es-archivo.png")
    assert_not texto.guardar
    assert_includes texto.errors.full_messages, "Foto de la factura no es un archivo"

    # Un PDF con extensión .jpg se guarda como PDF (por su contenido, no por el nombre)
    { "factura.png" => "image/png", "factura.pdf" => "application/pdf" }.each_with_index do |(nombre, tipo), i|
      declarado = i.zero? ? "image/png" : "image/jpeg"
      archivo = archivo_en_memoria(File.binread(Rails.root.join("test/fixtures/files/compras", nombre)),
                                   i.zero? ? nombre : "factura.jpg", declarado)
      compra = guardar!(lineas: [ [ @arroz, "1", "18" ] ], referencia: "F-#{tipo}", foto: archivo)
      registro = con_tenant(@empresa) { compra.registro.reload }
      assert registro.foto.attached?
      assert_equal tipo, registro.foto.blob.content_type
      assert_equal File.binread(Rails.root.join("test/fixtures/files/compras", nombre)), registro.foto.download
    end
    jpeg = archivo_en_memoria("\xFF\xD8\xFF\xE0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00\xFF\xD9".b, "foto del celular.JPG", "image/jpeg")
    jpg = guardar!(lineas: [ [ @arroz, "1", "18" ] ], referencia: "F-jpeg", foto: jpeg).registro.foto
    assert_equal [ "image/jpeg", "foto del celular.jpg" ], [ jpg.blob.content_type, jpg.filename.to_s ]
    webp = archivo_en_memoria("RIFF\x10\x00\x00\x00WEBPVP8 \x04\x00\x00\x00abcd".b, "f.webp", "image/webp")
    assert_equal "image/webp", guardar!(lineas: [ [ @arroz, "1", "18" ] ], referencia: "F-webp", foto: webp).registro.foto.blob.content_type
  end

  test "el modelo Compra también valida el tipo y el tamaño de la foto" do
    con_tenant(@empresa) do
      compra = Compra.new(bodega: @centro, usuario: @usuario, proveedor: "X")
      compra.foto.attach(io: StringIO.new("hola"), filename: "x.txt", content_type: "text/plain", identify: false)
      assert_not compra.valid?
      assert_includes compra.errors.full_messages, "Foto de la factura debe ser una imagen JPG, PNG o WEBP, o un PDF"

      compra = Compra.new(bodega: @centro, usuario: @usuario, proveedor: "X")
      compra.foto.attach(io: StringIO.new("x"), filename: "x.png", content_type: "image/png", identify: false)
      compra.foto.blob.byte_size = 10.megabytes + 1
      assert_not compra.valid?
      assert_includes compra.errors.full_messages, "Foto de la factura pesa más de 10 MB"
    end
  end

  test "bodega inactiva, de otra tienda no permitida o de otra empresa: no se registra" do
    bodegas(:norte).update!(activa: false)
    [ bodegas(:norte), bodegas(:segunda), "abc", "" ].each do |bodega|
      compra = formulario(lineas: [ [ @arroz, "1", "18" ] ], bodega: bodega)
      assert_cambian(0, 0) do
        assert_not compra.guardar
      end
      assert compra.errors[:bodega_id].any?, "bodega #{bodega.inspect}"
    end
  end

  test "un producto de otra empresa o un id mal escrito no se encuentra" do
    [ productos(:clavos).id.to_s, "#{@arroz.id}abc", "99999999999999999999999" ].each do |producto_id|
      compra = formulario(lineas: [ [ producto_id, "1", "18" ] ])
      assert_not compra.guardar
      assert_includes compra.lineas.first.errors.full_messages, "Producto no existe o está inactivo"
    end
  end

  test "doble envío: la misma compra enviada dos veces se registra una sola vez" do
    primera = guardar!(lineas: [ [ @arroz, "2", "18" ], [ @cerveza, "1", "22" ] ])
    segunda = nil
    assert_cambian(0, 0) do
      segunda = guardar!(lineas: [ [ @cerveza, "1", "22" ], [ @arroz, "2", "18" ] ])
    end
    assert segunda.repetida?
    assert_equal primera.registro, segunda.registro

    # Otra compra distinta del mismo proveedor sí se registra
    assert_cambian(1, 1) do
      assert_not guardar!(lineas: [ [ @arroz, "3", "18" ] ]).repetida?
    end
    # Pasado el momento, la misma compra es otra compra
    travel Inventario::Compra::VENTANA_DOBLE_ENVIO + 1.second do
      assert_cambian(1, 2) do
        assert_not guardar!(lineas: [ [ @arroz, "2", "18" ], [ @cerveza, "1", "22" ] ]).repetida?
      end
    end
  end

  test "el número de factura de un proveedor no se registra dos veces en la misma bodega" do
    guardar!(lineas: [ [ @arroz, "2", "18" ] ], referencia: "F-778", proveedor: "Dental Depot")
    compra = formulario(lineas: [ [ @cerveza, "5", "22" ] ], referencia: "f-778", proveedor: " dental depot ")
    assert_cambian(0, 0) do
      assert_not compra.guardar
    end
    assert_match(/Factura del proveedor ya está registrada para Dental Depot/, compra.errors.full_messages.to_sentence)

    # El mismo número de otro proveedor sí, y el del mismo proveedor en otra bodega (factura repartida) también
    assert guardar!(lineas: [ [ @cerveza, "5", "22" ] ], referencia: "F-778", proveedor: "Otro proveedor").registro
    assert guardar!(lineas: [ [ @cerveza, "5", "22" ] ], referencia: "F-778", proveedor: "Dental Depot", bodega: bodegas(:norte)).registro
  end

  test "atajo de una sola línea (producto_id, cantidad, costo)" do
    compra = con_tenant(@empresa) do
      Inventario::Compra.new(bodegas: Bodega.all, usuario: @usuario, bodega_id: @centro.id, producto_id: @frijol.id,
                             cantidad: "2.5", costo: "20.00", proveedor: "X")
    end
    assert con_tenant(@empresa) { compra.guardar }
    assert_equal 5_000, compra.registro.total_centavos
    assert_equal 2_500, existencia(@centro, @frijol)
  end

  test "encabezado: proveedor obligatorio y textos con tope; más de 100 líneas no" do
    compra = formulario(lineas: [ [ @arroz, "1", "18" ] ], proveedor: "  ")
    assert_not compra.guardar
    assert_includes compra.errors.full_messages, "Proveedor no puede estar en blanco"

    compra = formulario(lineas: [ [ @arroz, "1", "18" ] ], proveedor: "x" * 121, referencia: "r" * 121)
    assert_not compra.guardar
    assert compra.errors[:proveedor].any? && compra.errors[:referencia].any?

    compra = formulario(lineas: Array.new(101) { [ @arroz, "1", "18" ] })
    assert_not compra.guardar
    assert_includes compra.errors.full_messages, "Una compra lleva como máximo 100 líneas"
  end

  test "aislamiento: las compras de una empresa no se ven desde la otra" do
    propia = guardar!(lineas: [ [ @arroz, "1", "18" ] ]).registro
    ajena = con_tenant(empresas(:secundaria)) do
      bodegas_b = Bodega.all
      compra = Inventario::Compra.new(bodegas: bodegas_b, usuario: usuarios(:cajero_segunda), bodega_id: bodegas(:segunda).id,
                                      proveedor: "Ferremax", lineas: [ { producto_id: productos(:clavos).id, cantidad: "1", costo: "25" } ])
      assert compra.guardar, compra.errors.full_messages.to_sentence
      compra.registro
    end
    assert_aislado(Compra, propia: empresas(:principal), ajena: empresas(:secundaria))
    con_tenant(@empresa) do
      assert_equal [ propia.id ], Compra.pluck(:id)
      assert_raises(ActiveRecord::RecordNotFound) { Compra.find(ajena.id) }
    end
  end

  private
    # Reemplaza Inventario::Kardex.registrar! mientras corre el bloque (minitest 6 ya no trae stub).
    def con_kardex_reemplazado(reemplazo)
      original = Inventario::Kardex.method(:registrar!)
      Inventario::Kardex.define_singleton_method(:registrar!) { |**opciones| reemplazo.call(**opciones) }
      yield
    ensure
      Inventario::Kardex.define_singleton_method(:registrar!, original)
    end

    def conteos = sin_tenant { [ Compra.count, MovimientoInventario.count, ActiveStorage::Blob.count + ActiveStorage::Attachment.count ] }

    # Cuántas compras y movimientos (y, si se pide, blobs + adjuntos de Active Storage) agregó el bloque.
    def assert_cambian(compras, movimientos, archivos: nil)
      antes = conteos
      yield
      despues = conteos
      esperado = [ compras, movimientos ]
      real = [ despues[0] - antes[0], despues[1] - antes[1] ]
      unless archivos.nil?
        esperado << archivos
        real << despues[2] - antes[2]
      end
      assert_equal esperado, real, "cambios en [compras, movimientos, archivos]"
    end

    def formulario(lineas:, bodega: @centro, proveedor: "Dental Depot", referencia: nil, nota: nil, foto: nil)
      filas = lineas.map do |producto, cantidad, costo|
        { producto_id: producto.respond_to?(:id) ? producto.id : producto, cantidad: cantidad, costo: costo }
      end
      @ultimo = con_tenant(@empresa) do
        Inventario::Compra.new(bodegas: Bodega.all, usuario: @usuario, bodega_id: bodega.respond_to?(:id) ? bodega.id : bodega,
                               proveedor: proveedor, referencia: referencia, nota: nota, foto: foto, lineas: filas)
      end
      ConTenant.new(@ultimo, @empresa)
    end

    def guardar!(**opciones)
      compra = formulario(**opciones)
      assert compra.guardar, "No se guardó: #{compra.errors.full_messages.to_sentence}"
      compra
    end

    # Envuelve el formulario para que guardar corra con la empresa fijada (como en el controlador).
    class ConTenant < SimpleDelegator
      def initialize(formulario, empresa)
        super(formulario)
        @empresa = empresa
      end

      def guardar = ActsAsTenant.with_tenant(@empresa) { __getobj__.guardar }
    end
end
