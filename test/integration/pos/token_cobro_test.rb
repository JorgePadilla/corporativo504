require "test_helper"

# La pantalla de venta manda un token de cobro por carga: el doble envío del mismo formulario cobra una sola vez.
class PosTokenCobroIntegracionTest < ActionDispatch::IntegrationTest
  setup do
    @caja = cajas(:caja1) # sesión abierta de la cajera
    iniciar_sesion(usuarios(:cajero))
  end

  def token_de_la_pantalla
    get pos_venta_path(@caja)
    assert_response :success
    css_select("input[name=token_cobro]").first["value"]
  end

  def cobrar(token, lineas: [ { producto_id: productos(:arroz).id, cantidad: "2", descuento: "" } ])
    post pos_cobros_path(@caja), params: { lineas: lineas, forma: "efectivo", efectivo_recibido: "100", token_cobro: token }
  end

  def conteos = sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count ] }

  test "cada carga de la pantalla trae un token distinto" do
    primero = token_de_la_pantalla
    segundo = token_de_la_pantalla

    assert_match Pago::FORMATO_TOKEN_COBRO, primero
    refute_equal primero, segundo
  end

  test "doble envío con el mismo token: una factura, un pago, el kardex una vez y la misma venta en pantalla" do
    token = token_de_la_pantalla
    cobrar(token)
    assert_response :see_other
    primera = response.location
    antes = conteos

    cobrar(token)
    assert_response :see_other
    assert_equal primera, response.location
    assert_equal antes, conteos
    assert_equal [ 1, 1, 1 ], conteos
    assert_equal token, sin_tenant { Pago.sole.token_cobro }
  end

  test "dos pestañas (dos tokens) con el mismo carrito: dos ventas" do
    uno = token_de_la_pantalla
    dos = token_de_la_pantalla
    cobrar(uno)
    cobrar(dos)

    assert_response :see_other
    assert_equal 2, sin_tenant { Factura.count }
  end

  test "el mismo token con otro carrito se rechaza (422) y la pantalla trae un token nuevo" do
    token = token_de_la_pantalla
    cobrar(token)
    antes = conteos

    cobrar(token, lineas: [ { producto_id: productos(:cerveza).id, cantidad: "1", descuento: "" } ])
    assert_response :unprocessable_entity
    assert_select "#alert", text: /Esta pantalla ya cobró la venta 000-001-01-00000001/
    assert_equal antes, conteos
    nuevo = css_select("input[name=token_cobro]").first["value"]
    refute_equal token, nuevo

    cobrar(nuevo, lineas: [ { producto_id: productos(:cerveza).id, cantidad: "1", descuento: "" } ])
    assert_response :see_other
    assert_equal 2, sin_tenant { Factura.count }
  end

  test "un token con forma rara se ignora (cobra como una pantalla sin token)" do
    cobrar("no válido")
    assert_response :see_other
    assert_nil sin_tenant { Pago.sole.token_cobro }
  end
end
