require "test_helper"

class SeguridadFormatosNoHtmlTest < ActionDispatch::IntegrationTest
  setup do
    @factura = crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                                pagos: [ { forma: :efectivo, monto_centavos: :total } ])
    iniciar_sesion(usuarios(:admin))
  end

  test "imprimir factura .json" do
    get fiscal_imprimir_factura_path(@factura, format: :json)
    assert_includes [ 404, 406 ], response.status
  end

  test "imprimir cierre .json" do
    get caja_imprimir_cierre_path(sesiones_caja(:abierta), format: :json)
    assert_includes [ 404, 406 ], response.status
  end

  test "anular .json" do
    post fiscal_anulaciones_path(@factura, format: :json), params: { motivo: "" }
    assert_includes [ 406, 422 ], response.status
  end

  test "nota de crédito .json" do
    post fiscal_crear_nota_credito_path(@factura, format: :json), params: { motivo: "" }
    assert_includes [ 406, 422 ], response.status
  end

  test "cobro .json" do
    post pos_cobros_path(cajas(:caja1), format: :json), params: { forma: "efectivo" }
    assert_includes [ 406, 422 ], response.status
  end
end
