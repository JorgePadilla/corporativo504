require "test_helper"

# Doble clic o reintento de red en el formulario de nota de crédito: una sola nota, un solo pago de lo devuelto y
# una sola entrada de kardex; el segundo envío lleva a la nota ya emitida (hallazgo de QA en el PR de fiscal).
class FiscalNotaCreditoDobleEnvioTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
    @cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    @factura = Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                                   .emitir!(tipo: :factura, cliente: @cliente,
                                            lineas: [ { producto: productos(:arroz), cantidad_milesimas: 3_000 } ])
    iniciar_sesion(usuarios(:supervisor))
  end

  def clave = "#{productos(:arroz).id}-#{productos(:arroz).precio_centavos}"
  def datos(motivo: "Bolsa rota") = { cantidades: { clave => "1" }, motivo: motivo, forma_pago: "efectivo", sesion_caja_id: @sesion.id }
  def notas = con_tenant(@empresa) { Factura.nota_credito.order(:id).to_a }
  def devuelto_en_efectivo = con_tenant(@empresa) { Pago.joins(:factura).where(facturas: { tipo_documento: "06" }).sum(:monto_centavos) }
  def devoluciones_kardex = con_tenant(@empresa) { MovimientoInventario.where(tipo: "devolucion").count }

  test "el mismo formulario enviado dos veces no emite dos notas ni devuelve el efectivo dos veces" do
    post fiscal_crear_nota_credito_path(@factura), params: datos
    assert_response :redirect
    nota = notas.sole
    post fiscal_crear_nota_credito_path(@factura), params: datos # doble clic / reintento de red

    assert_redirected_to fiscal_factura_path(nota), "el reenvío lleva a la nota ya emitida"
    follow_redirect!
    assert_match "ya se emitió", response.body
    assert_equal [ nota ], notas, "un reenvío idéntico emitió una segunda nota"
    assert_equal 2_150, devuelto_en_efectivo
    assert_equal 1, devoluciones_kardex
  end

  test "pasada la ventana, o con otro motivo, una devolución igual sí se emite" do
    post fiscal_crear_nota_credito_path(@factura), params: datos
    post fiscal_crear_nota_credito_path(@factura), params: datos(motivo: "Otra bolsa rota")
    assert_equal 2, notas.size

    travel Facturacion::NotaCredito::VENTANA_REPETIDA + 1.second do
      post fiscal_crear_nota_credito_path(@factura), params: datos
    end
    assert_equal 3, notas.size
    assert_equal 3 * 2_150, devuelto_en_efectivo
  end

  test "el botón se bloquea mientras se envía" do
    get fiscal_nueva_nota_credito_path(@factura)
    assert_select "#form-nota-credito input[type=submit][data-turbo-submits-with]"
  end
end
