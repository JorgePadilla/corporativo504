require "test_helper"

# Pantalla de venta y cobro (frente pos): acceso por rol, tienda y turno, aislamiento entre empresas,
# avisos de CAI y el cobro de punta a punta.
class PosVentaTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @caja = cajas(:caja1) # sesión abierta de la cajera
  end

  def abrir!(caja, usuario) = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(caja), usuario: usuarios(usuario)) }

  def cobrar(caja = @caja, lineas: [ { producto_id: productos(:arroz).id, cantidad: "2", descuento: "" } ], **extra)
    post pos_cobros_path(caja), params: { lineas: lineas, forma: "efectivo", efectivo_recibido: "100", serie_vista: "0", **extra }
  end

  def facturas = sin_tenant { Factura.count }

  test "la cajera escoge su caja y ve la pantalla de venta con la factura siguiente" do
    iniciar_sesion(usuarios(:cajero))
    get pos_root_path
    assert_response :success
    assert_select "#cajas h2", text: "Caja 1"
    assert_select "#cajas h2", text: "Caja Norte", count: 0 # es de la Tienda Centro
    assert_select "a[href=?]", pos_venta_path(@caja), text: "Vender"

    get pos_venta_path(@caja)
    assert_response :success
    assert_select "h1", "Caja 1"
    assert_select "#factura-siguiente", "000-001-01-00000001"
    assert_select "#pos-tarjetas button[aria-label=?]", "Agregar Arroz Progreso 1 lb"
    assert_select "form#pos-cobro[action=?]", pos_cobros_path(@caja)
    assert_select "input[name=serie_vista][value='0']"
    assert_select "#estado-caja", text: /Caja abierta/
    assert_select "#aviso-cai", count: 0
  end

  test "bodeguero: acceso denegado en todas las pantallas de pos" do
    iniciar_sesion(usuarios(:bodeguero))
    get pos_root_path
    assert_response :forbidden
    get pos_venta_path(@caja)
    assert_response :forbidden
    get pos_productos_path(@caja, q: "arroz")
    assert_response :forbidden
    get pos_clientes_path(documento: "05019005123499"), as: :json
    assert_response :forbidden
    assert_no_difference(-> { facturas }) { cobrar }
    assert_response :forbidden
  end

  test "cajero: no vende en una caja de otra tienda ni en el turno de otro cajero" do
    abrir!(:caja_norte, :admin)
    abrir!(:caja2, :admin)
    iniciar_sesion(usuarios(:cajero))

    get pos_venta_path(cajas(:caja_norte))
    assert_response :forbidden
    get pos_venta_path(cajas(:caja2))
    assert_response :forbidden
    assert_no_difference(-> { facturas }) { cobrar(cajas(:caja2)) }
    assert_response :forbidden
  end

  test "el supervisor vende en cualquier caja abierta de su tienda" do
    abrir!(:caja2, :admin)
    iniciar_sesion(usuarios(:supervisor))
    get pos_venta_path(cajas(:caja2))
    assert_response :success
    cobrar(cajas(:caja2))
    assert_response :see_other
    assert_equal "000-002-01-00000001", sin_tenant { Factura.last.numero }
  end

  test "aislamiento: la caja y los productos de otra empresa no se ven" do
    iniciar_sesion(usuarios(:cajero))
    get pos_venta_path(@caja)
    assert_respuesta_aislada(productos(:clavos).nombre, cajas(:caja_segunda).nombre)

    get pos_productos_path(@caja, q: "Clavo")
    assert_respuesta_aislada(productos(:clavos).nombre)
    get pos_productos_path(@caja, q: productos(:clavos).codigo)
    assert_respuesta_aislada(productos(:clavos).nombre)

    get pos_venta_path(cajas(:caja_segunda))
    assert_response :not_found
    assert_no_difference(-> { facturas }) { cobrar(cajas(:caja_segunda)) }
    assert_response :not_found

    # Un producto de otra empresa en el carrito no se vende.
    assert_no_difference(-> { facturas }) { cobrar(lineas: [ { producto_id: productos(:clavos).id, cantidad: "1" } ]) }
    assert_response :unprocessable_entity
    assert_match "ya no existe", response.body
    refute_match productos(:clavos).nombre, response.body, "el carrito repuesto no trae el producto ajeno"

    # El cliente con ese RTN existe solo en la otra empresa.
    con_tenant(empresas(:secundaria)) { Cliente.create!(nombre: "Ferretería ajena", rtn: "05019005123499") }
    get pos_clientes_path(documento: "0501-9005-123499"), as: :json
    assert_response :success
    assert_equal({ "encontrado" => false, "nombre" => nil }, response.parsed_body)
  end

  test "sin turno abierto: manda a abrir la caja" do
    iniciar_sesion(usuarios(:admin))
    get pos_venta_path(cajas(:caja2))
    if respond_to?(:caja_abrir_path)
      assert_redirected_to caja_abrir_path(cajas(:caja2))
    else
      assert_response :success
      assert_select "h2", "Caja 2 está cerrada"
    end
    assert_no_difference(-> { facturas }) { cobrar(cajas(:caja2)) }
    assert_redirected_to pos_venta_path(cajas(:caja2))
  end

  test "CAI por vencer: la pantalla avisa con días y facturas restantes" do
    abrir!(:caja2, :admin)
    iniciar_sesion(usuarios(:admin))
    get pos_venta_path(cajas(:caja2))
    assert_response :success
    assert_select "#estado-caja", text: /CAI vence en 12 días · quedan 300 facturas/
    assert_select "button#pos-cobrar"
  end

  test "CAI vencido: la pantalla bloquea el cobro con el aviso y el servidor no factura" do
    abrir!(:caja_norte, :admin)
    iniciar_sesion(usuarios(:admin))
    get pos_venta_path(cajas(:caja_norte))
    assert_response :success
    assert_select "#estado-caja", text: /CAI vencido o agotado/
    assert_select "#aviso-cai", text: /Caja Norte no puede facturar: su CAI está vencido o agotado/
    assert_select "[data-pos--venta-bloqueado-value=true]"

    assert_no_difference(-> { facturas }) { cobrar(cajas(:caja_norte)) }
    assert_response :unprocessable_entity
    assert_select "#alert", text: /su CAI venció/
  end

  test "cobrar: factura, pago con vuelto y panel Venta lista con el desglose de la factura" do
    iniciar_sesion(usuarios(:cajero))
    cobrar(lineas: [ { producto_id: productos(:arroz).id, cantidad: "2", descuento: "" },
                     { producto_id: productos(:frijol).id, cantidad: "1.5", descuento: "2.00" },
                     { producto_id: productos(:cerveza).id, cantidad: "1", descuento: "" } ],
           efectivo_recibido: "1,000")

    factura = sin_tenant { Factura.last }
    assert_redirected_to pos_venta_path(@caja, venta: factura.id)
    assert_equal 4_300 + 4_000 + 3_000, factura.total_centavos
    pago = sin_tenant { factura.pagos.sole }
    assert_equal [ 100_000, 100_000 - 11_300 ], [ pago.efectivo_recibido_centavos, pago.vuelto_centavos ]

    follow_redirect!
    assert_response :success
    assert_select "#venta-lista-titulo", "Venta lista"
    assert_select "#venta-lista-numero", "000-001-01-00000001"
    assert_select "#venta-lista-total", "L 113.00"
    assert_select "#venta-lista-vuelto", "L 887.00"
    assert_select "#venta-lista dd", text: lempiras_de(factura.isv15_centavos)
    assert_select "#aviso-stock", text: /Stock negativo en Bodega Centro/ # sin compras previas
    assert_select "#factura-siguiente", "000-001-01-00000002"
    if respond_to?(:fiscal_imprimir_factura_path)
      assert_select "a[href=?]", fiscal_imprimir_factura_path(factura), text: "Imprimir factura"
    else
      assert_select "#venta-lista button", text: "Imprimir factura"
    end
  end

  test "el precio sale del catálogo aunque la pantalla mande otro" do
    iniciar_sesion(usuarios(:cajero))
    cobrar(lineas: [ { producto_id: productos(:arroz).id, cantidad: "1", precio: "1", precio_unit_centavos: "1" } ])
    assert_equal 2_150, sin_tenant { Factura.last.total_centavos }
  end

  test "rechazo: vuelve a la pantalla con el aviso y el carrito como estaba" do
    iniciar_sesion(usuarios(:cajero))
    assert_no_difference(-> { facturas }) do
      cobrar(lineas: [ { producto_id: productos(:frijol).id, cantidad: "2.5", descuento: "1.00" } ], efectivo_recibido: "50")
    end
    assert_response :unprocessable_entity
    assert_select "#alert", "El efectivo recibido (L 50.00) no alcanza para el total de L 69.00."
    carrito = JSON.parse(css_select("#pos-venta").first["data-pos--venta-lineas-value"])
    assert_equal [ [ productos(:frijol).id, "2.5", "1.00", 2_800 ] ], carrito.map { |l| l.values_at("id", "cantidad", "descuento", "precio") }
    assert_select "input[name=efectivo_recibido][value='50']"
  end

  test "cantidad con coma decimal: mensaje de Cantidad y no factura" do
    iniciar_sesion(usuarios(:cajero))
    assert_no_difference(-> { facturas }) { cobrar(lineas: [ { producto_id: productos(:frijol).id, cantidad: "1,5" } ]) }
    assert_response :unprocessable_entity
    assert_select "#alert", text: /Frijol rojo \(libra\): Cantidad no válida: "1,5" \(la coma solo separa miles/
  end

  test "efectivo con más de dos decimales no se acepta" do
    iniciar_sesion(usuarios(:cajero))
    assert_no_difference(-> { facturas }) { cobrar(efectivo_recibido: "100.505") }
    assert_select "#alert", text: /El efectivo recibido lleva máximo 2 decimales/
  end

  test "doble clic: el segundo envío con la misma serie vista muestra la misma venta" do
    iniciar_sesion(usuarios(:cajero))
    cobrar
    primera = response.location
    assert_difference(-> { facturas }, 0) { cobrar }
    assert_equal primera, response.location
    assert_equal 1, facturas
  end

  test "montos y cantidades enormes: aviso al cajero (422), no error del servidor" do
    iniciar_sesion(usuarios(:cajero))
    enorme = "99999999999999999999"
    assert_no_difference(-> { facturas }) { cobrar(efectivo_recibido: enorme) }
    assert_response :unprocessable_entity
    assert_select "#alert", text: /El efectivo recibido pasa del máximo de L 1,000,000,000.00/

    assert_no_difference(-> { facturas }) { cobrar(lineas: [ { producto_id: productos(:arroz).id, cantidad: enorme, descuento: "" } ]) }
    assert_response :unprocessable_entity
    assert_select "#alert", text: /La cantidad de Arroz Progreso 1 lb pasa del máximo de 1,000,000/

    assert_no_difference(-> { facturas }) { cobrar(lineas: [ { producto_id: productos(:arroz).id, cantidad: "1", descuento: enorme } ]) }
    assert_response :unprocessable_entity
    assert_select "#alert", text: /El descuento de Arroz Progreso 1 lb pasa del máximo/
  end

  # Hallazgo de QA: con la huella solo de líneas y forma de pago, la venta al Cliente Dos se descartaba como
  # repetida y se mostraba la factura del Cliente Uno. Ahora se rechaza (422) con la serie nueva en la pantalla,
  # y al cobrar de nuevo queda la factura del Cliente Dos.
  test "dos pestañas de la misma caja: la venta a otro cliente con el mismo carrito no se toma por doble clic" do
    iniciar_sesion(usuarios(:cajero))
    arroz = [ { producto_id: productos(:arroz).id, cantidad: "1", descuento: "" } ]
    cobrar(lineas: arroz, efectivo_recibido: "50", cliente_documento: "05019005123499", cliente_nombre: "Cliente Uno, S.A.")
    assert_response :see_other
    primera = response.location

    dos = { lineas: arroz, efectivo_recibido: "100", cliente_documento: "08019005000001", cliente_nombre: "Cliente Dos, S.A." }
    conteos = -> { sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] } }
    antes = conteos.call
    cobrar(**dos)
    assert_equal antes, conteos.call, "la venta al Cliente Dos no deja factura, pago ni kardex"
    assert_response :unprocessable_entity
    assert_select "#alert", text: /Se registró otra venta en Caja 1/
    assert_select "input[name=serie_vista][value='1']"

    cobrar(**dos, serie_vista: "1")
    assert_response :see_other
    refute_equal primera, response.location
    assert_equal "08019005000001", sin_tenant { Factura.order(:id).last.cliente_rtn }
    assert_equal 2, facturas
  end

  test "tarjeta con referencia y cliente con RTN nuevo" do
    iniciar_sesion(usuarios(:cajero))
    cobrar(forma: "tarjeta", referencia: "Voucher 991", cliente_documento: "0501-9005-123499",
           cliente_nombre: "Distribuidora del Norte, S.A.")
    factura = sin_tenant { Factura.last }
    assert_equal "05019005123499", factura.cliente_rtn
    assert_equal "Voucher 991", sin_tenant { factura.pagos.sole.referencia }

    get pos_clientes_path(documento: "05019005123499"), as: :json
    assert_equal({ "encontrado" => true, "nombre" => "Distribuidora del Norte, S.A." }, response.parsed_body)
  end

  test "búsqueda: por nombre, por categoría y por código exacto (escáner)" do
    iniciar_sesion(usuarios(:cajero))
    get pos_productos_path(@caja, q: "frij")
    assert_select "#pos-tarjetas button", count: 1
    assert_select "#pos-tarjetas button[data-exacto]", count: 0

    get pos_productos_path(@caja, categoria: "Bebidas")
    assert_select "#pos-tarjetas button", count: 1
    assert_select "button[aria-pressed=true]", "Bebidas"

    get pos_productos_path(@caja, q: productos(:arroz).codigo)
    assert_select "#pos-tarjetas button[data-exacto]", count: 1
    assert_select "#pos-tarjetas button[data-pos--venta-precio-param='2150']"

    get pos_productos_path(@caja, q: "100%_raro")
    assert_select "#pos-tarjetas", count: 0
    assert_select "[role=status]", text: /No hay productos/
  end

  test "carrito vacío o mal formado: aviso, sin error del servidor" do
    iniciar_sesion(usuarios(:cajero))
    assert_no_difference(-> { facturas }) do
      post pos_cobros_path(@caja), params: { forma: "efectivo" }
      assert_response :unprocessable_entity
      post pos_cobros_path(@caja), params: { lineas: [ "x" ], forma: "efectivo" }
      assert_response :unprocessable_entity
    end
    assert_select "#alert", "Agregue al menos un producto a la venta."
  end

  test "parámetros con forma de hash (URL armada a mano): se ignoran, sin error del servidor" do
    iniciar_sesion(usuarios(:cajero))
    get pos_productos_path(@caja, categoria: { a: "b" })
    assert_response :success
    assert_select "#pos-tarjetas button[aria-label=?]", "Agregar Arroz Progreso 1 lb"
    get pos_productos_path(@caja, q: { a: "b" })
    assert_response :success
    get pos_venta_path(@caja, venta: { a: "b" })
    assert_response :success
    assert_select "#venta-lista-titulo", count: 0
    get pos_clientes_path(documento: { a: "b" }), as: :json
    assert_response :success
    assert_equal({ "encontrado" => false, "nombre" => nil }, response.parsed_body)

    cobrar(cliente_documento: { a: "b" }, cliente_nombre: { a: "b" }, forma: { a: "b" }, efectivo_recibido: { a: "b" },
           referencia: { a: "b" }, serie_vista: { a: "b" })
    assert_response :unprocessable_entity
    assert_select "#alert", "Escoja la forma de pago."
  end

  private
    def lempiras_de(centavos) = Dinero.lempiras(centavos)
end
