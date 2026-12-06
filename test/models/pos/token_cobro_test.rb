require "test_helper"

# Idempotencia del cobro en la base (pagos.token_cobro): un token por carga de la pantalla de venta.
class PosTokenCobroTest < ActiveSupport::TestCase
  TOKEN = "token-de-prueba-0001".freeze

  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta) # Caja 1, cajero
  end

  def arroz = [ { producto: productos(:arroz), cantidad_milesimas: 2_000 } ]

  def cobro(sesion = @sesion, usuario = usuarios(:cajero)) = Ventas::Cobrar.new(sesion_caja: sesion, usuario: usuario)

  def cobrar!(sesion: @sesion, usuario: usuarios(:cajero), lineas: arroz, **opciones)
    cobro(sesion, usuario).cobrar!(lineas: lineas, forma: :efectivo, efectivo_recibido_centavos: 5_000, **opciones)
  end

  def conteos
    sin_tenant { [ Factura.count, Pago.count, MovimientoInventario.count, SerieDocumento.sum(:ultimo_numero) ] }
  end

  test "doble envío con el mismo token: la misma factura, un solo pago, kardex una vez y un solo número" do
    primero = cobrar!(token_cobro: TOKEN)
    refute_predicate primero, :repetida?
    assert_equal TOKEN, primero.pago.reload.token_cobro
    antes = conteos

    segundo = cobrar!(token_cobro: TOKEN)
    assert_predicate segundo, :repetida?
    assert_equal primero.factura, segundo.factura
    assert_equal primero.pago, segundo.pago
    assert_equal antes, conteos
  end

  test "con token no se mira la serie vista: otra pestaña con el mismo carrito es otra venta" do
    primero = cobrar!(token_cobro: TOKEN, serie_vista: 0)
    segundo = cobrar!(token_cobro: "otra-pestana-000002", serie_vista: 0)

    refute_predicate segundo, :repetida?
    refute_equal primero.factura, segundo.factura
    assert_equal "000-001-01-00000002", segundo.factura.numero
  end

  test "el mismo token con otro carrito (pantalla vieja reenviada) se rechaza sin cobrar" do
    primero = cobrar!(token_cobro: TOKEN)
    antes = conteos

    error = assert_raises(Ventas::Error) do
      cobrar!(token_cobro: TOKEN, lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 1_000 } ])
    end
    assert_equal "Esta pantalla ya cobró la venta #{primero.factura.numero}. Revise el carrito y cobre de nuevo.", error.message
    assert_equal antes, conteos
  end

  test "el token del cobro de otro usuario no devuelve su factura" do
    cobrar!(token_cobro: TOKEN)
    antes = conteos

    assert_raises(Ventas::Error) { cobrar!(usuario: usuarios(:supervisor), token_cobro: TOKEN) }
    assert_equal antes, conteos
  end

  test "si dos envíos insertan a la vez, el índice único rechaza el segundo y se devuelve la factura del primero" do
    primero = cobrar!(token_cobro: TOKEN)
    antes = conteos

    # La carrera: la primera búsqueda por token no ve el pago del otro envío y el INSERT choca con el índice.
    carrera = cobro
    vistas = 0
    carrera.define_singleton_method(:venta_con_token) do |token, pedido|
      (vistas += 1) == 1 ? nil : super(token, pedido)
    end
    resultado = carrera.cobrar!(lineas: arroz, forma: :efectivo, efectivo_recibido_centavos: 5_000, token_cobro: TOKEN)

    assert_equal 2, vistas
    assert_predicate resultado, :repetida?
    assert_equal primero.factura, resultado.factura
    assert_equal antes, conteos, "el segundo intento no deja factura, pago, kardex ni número"
  end

  test "token vacío es nil; un token con otro formato es un error de programación" do
    assert_nil Pago.normalizar_token_cobro("  ")
    assert_nil Pago.normalizar_token_cobro(nil)
    assert_raises(ArgumentError) { Pago.normalizar_token_cobro("corto") }
    assert_raises(ArgumentError) { Pago.normalizar_token_cobro("con espacios dentro 123") }

    sin_token = [ cobrar!(token_cobro: ""), cobrar!(lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 1_000 } ]) ]
    assert_equal [ nil, nil ], sin_token.map { |r| r.pago.reload.token_cobro }

    con_tenant(@empresa) do
      invalido = Pago.new(factura: sin_token.first.factura, forma: :tarjeta, monto_centavos: 100, token_cobro: "x")
      refute invalido.valid?
      assert invalido.errors.of_kind?(:token_cobro, :invalid)
    end
  end

  test "el token es único por empresa: el mismo token en la otra empresa es otro cobro (aislamiento)" do
    propio = cobrar!(token_cobro: TOKEN)
    ajeno = cobrar!(sesion: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda),
                    lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000 } ], token_cobro: TOKEN)

    refute_predicate ajeno, :repetida?
    refute_equal propio.factura.empresa_id, ajeno.factura.empresa_id
    assert_equal TOKEN, ajeno.pago.reload.token_cobro
    assert_aislado(Pago, propia: @empresa, ajena: empresas(:secundaria))

    assert_raises(ActiveRecord::RecordNotUnique) do
      con_tenant(@empresa) { Pago.create!(factura: propio.factura, forma: :tarjeta, monto_centavos: 100, token_cobro: TOKEN) }
    end
  end
end
