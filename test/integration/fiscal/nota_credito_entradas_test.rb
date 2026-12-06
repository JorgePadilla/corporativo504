require "test_helper"

# Formularios de nota de crédito que no vienen de la pantalla (cantidades como texto suelto, sesión como hash):
# aviso 422 con el formulario, nunca un 500, y no se emite nada (hallazgo de QA en el PR de fiscal).
class FiscalNotaCreditoEntradasTest < ActionDispatch::IntegrationTest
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
  def notas = con_tenant(@empresa) { Factura.nota_credito.count }

  test "cantidades como texto suelto (no un hash) se rechaza con 422 y el formulario, no revienta con 500" do
    post fiscal_crear_nota_credito_path(@factura),
         params: { cantidades: "abc", motivo: "x", forma_pago: "efectivo", sesion_caja_id: @sesion.id }
    assert_response :unprocessable_entity
    assert_select "#form-nota-credito"
    assert_match "Indique qué se devuelve", response.body
    assert_equal 0, notas
  end

  test "una cantidad que llega como hash o lista en vez de texto se ignora sin 500" do
    post fiscal_crear_nota_credito_path(@factura),
         params: { cantidades: { clave => { "x" => "1" } }, motivo: "x", forma_pago: "efectivo", sesion_caja_id: @sesion.id }
    assert_response :unprocessable_entity
    post fiscal_crear_nota_credito_path(@factura),
         params: { cantidades: { clave => [ "1" ] }, motivo: "x", forma_pago: "efectivo", sesion_caja_id: { "a" => "1" } }
    assert_response :unprocessable_entity
    assert_equal 0, notas
  end
end
