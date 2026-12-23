require "test_helper"

# Recibo sin CAI por HTTP (docs/DECISIONES.md, 22 de diciembre de 2026): emitir desde el carrito, imprimir, listar,
# facturar y anular, con los permisos de cada rol.
class PosRecibosTest < ActionDispatch::IntegrationTest
  include ServiciosPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @caja = cajas(:caja1) # turno abierto de la cajera
    entrada!(productos(:arroz), 10_000)
  end

  def emitir_http(caja = @caja, lineas: [ { producto_id: productos(:arroz).id, cantidad: "2", descuento: "" } ], **extra)
    post pos_caja_recibos_path(caja), params: { lineas: lineas, forma: "efectivo", efectivo_recibido: "100.00",
                                                token_cobro: SecureRandom.urlsafe_base64(24), **extra }
  end

  def ultimo_recibo = sin_tenant { Recibo.order(:id).last }

  test "la cajera cobra con recibo: no emite factura, descuenta stock y muestra el panel con el número" do
    iniciar_sesion(usuarios(:cajero))
    get pos_venta_path(@caja)
    assert_select "button#pos-recibo[formaction=?]", pos_caja_recibos_path(@caja), text: /Recibo \(sin CAI\)/

    facturas = sin_tenant { Factura.count }
    emitir_http
    recibo = ultimo_recibo
    assert_redirected_to pos_venta_path(@caja, recibo_listo: recibo.id)
    assert_equal facturas, sin_tenant { Factura.count }
    assert_equal 8_000, stock_de(productos(:arroz))

    follow_redirect!
    assert_select "#recibo-listo-numero", "R-000-001-00000001"
    assert_select "#recibo-listo-total", "L 43.00"
    assert_select "#recibo-listo-vuelto", "Vuelto L 57.00"
  end

  test "imprimir: dice RECIBO, NO ES FACTURA, sin CAI ni rango del SAR" do
    iniciar_sesion(usuarios(:cajero))
    emitir_http
    get imprimir_pos_recibo_path(ultimo_recibo)
    assert_response :success
    assert_select "#recibo-80mm"
    assert_select "#leyenda-no-fiscal", /NO ES FACTURA/
    assert_select "#documento", /R-000-001-00000001/
    refute_includes response.body, "CAI"
    refute_includes response.body, "Rango autorizado"
  end

  test "listado con filtros y búsqueda; la cajera solo ve los de su tienda" do
    iniciar_sesion(usuarios(:cajero))
    emitir_http(tipo_cliente: "rtn", cliente_documento: "08019005123499", cliente_nombre: "Distribuidora, S.A.")
    get pos_recibos_path
    assert_response :success
    assert_select "#recibos", /R-000-001-00000001/
    assert_select "nav", /Recibos/

    get pos_recibos_path(q: "distribuidora", estado: "pendiente")
    assert_select "#recibos", /Distribuidora/
    get pos_recibos_path(estado: "anulado")
    assert_select "#recibos", text: /R-000-001/, count: 0
  end

  test "facturar desde el detalle: una factura con CAI en la caja abierta, sin volver a cobrar" do
    iniciar_sesion(usuarios(:cajero))
    emitir_http
    recibo = ultimo_recibo
    get pos_recibo_path(recibo)
    assert_select "#facturar-recibo select[name=sesion_caja_id] option", 1
    assert_select "#anular-recibo", 0, "la cajera no anula"

    post facturar_pos_recibo_path(recibo), params: { sesion_caja_id: sesiones_caja(:abierta).id, cliente_documento: "08019005123499",
                                                     cliente_nombre: "Distribuidora, S.A." }
    assert_redirected_to pos_recibo_path(recibo)
    follow_redirect!
    assert_includes response.body, "quedó facturado con la factura 000-001-01-00000001"
    con_tenant(@empresa) do
      assert_predicate recibo.reload, :estado_facturado?
      assert_equal "08019005123499", recibo.factura.cliente_rtn
    end
    assert_equal 8_000, stock_de(productos(:arroz))

    iniciar_sesion(usuarios(:admin))
    get fiscal_factura_path(recibo.factura)
    assert_select "#recibo-origen", /R-000-001-00000001/
  end

  test "facturar en un turno ajeno o de otra tienda no se puede" do
    iniciar_sesion(usuarios(:cajero))
    emitir_http
    recibo = ultimo_recibo
    otra = con_tenant(@empresa) { SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:supervisor), fondo_inicial_centavos: 0) }

    post facturar_pos_recibo_path(recibo), params: { sesion_caja_id: otra.id }
    assert_redirected_to pos_recibo_path(recibo)
    assert_match "Escoja una caja abierta", flash[:alert]
    con_tenant(@empresa) { assert_predicate recibo.reload, :estado_pendiente? }
  end

  test "anular: solo admin o supervisor, con motivo; devuelve el stock" do
    iniciar_sesion(usuarios(:cajero))
    emitir_http
    recibo = ultimo_recibo
    post anular_pos_recibo_path(recibo), params: { motivo: "Error" }
    assert_response :forbidden
    con_tenant(@empresa) { assert_predicate recibo.reload, :estado_pendiente? }

    iniciar_sesion(usuarios(:supervisor))
    get pos_recibo_path(recibo)
    assert_select "#anular-recibo"
    post anular_pos_recibo_path(recibo), params: { motivo: "Se cobró dos veces" }
    assert_redirected_to pos_recibo_path(recibo)
    con_tenant(@empresa) { assert_predicate recibo.reload, :estado_anulado? }
    assert_equal 10_000, stock_de(productos(:arroz))
  end

  test "un recibo de otra empresa no se encuentra" do
    con_tenant(empresas(:secundaria)) { entrada!(productos(:clavos), 5_000, bodega: bodegas(:segunda)) }
    ajeno = Ventas::EmitirRecibo.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                                .emitir!(lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000, descuento_centavos: 0 } ], forma: :efectivo)
                                .recibo
    iniciar_sesion(usuarios(:cajero))
    get pos_recibo_path(ajeno)
    assert_response :not_found
  end

  test "el bodeguero no ve recibos" do
    iniciar_sesion(usuarios(:bodeguero))
    get pos_recibos_path
    assert_response :forbidden
  end

  test "un descuento sobre el límite vuelve al carrito y pide autorización" do
    sin_tenant { @empresa.update!(descuento_libre_pct: 50) }
    iniciar_sesion(usuarios(:cajero))
    emitir_http(lineas: [ { producto_id: productos(:arroz).id, cantidad: "1", descuento: "10.00" } ])
    assert_response :unprocessable_entity
    assert_select "#pos-autorizacion-descuento"
    assert_equal 0, sin_tenant { Recibo.count }
  end

  test "el cierre y el panel avisan los recibos pendientes de facturar" do
    iniciar_sesion(usuarios(:cajero))
    emitir_http
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path
    assert_select "#recibos-pendientes-cierre", /1 recibo pendiente de facturar/
    get root_path
    assert_select "#recibos-pendientes", /1 recibo pendiente de facturar/
  end
end
