require "test_helper"

# QA caja: parámetros con forma inesperada responden 422 con un aviso (o redirigen con el aviso), no 500.
class CajaParametrosMalformadosTest < ActionDispatch::IntegrationTest
  setup { iniciar_sesion(usuarios(:cajero)) }

  test "conteo como texto" do
    sesion = sesiones_caja(:abierta)
    post caja_cierre_path(sesion), params: { conteo: "abc" }
    assert_response :unprocessable_entity
    assert_match "El conteo no es válido", response.body
    assert sesion.reload.abierta?
  end

  test "una denominación con un arreglo en vez de un número no cuenta" do
    sesion = sesiones_caja(:abierta)
    post caja_cierre_path(sesion), params: { conteo: { "50000" => [ "1", "2" ] } }
    assert_redirected_to caja_sesion_path(sesion)
    assert_equal 0, sesion.reload.efectivo_contado_centavos
  end

  test "apertura como texto" do
    post caja_abrir_path(cajas(:caja2)), params: { apertura: "abc" }
    assert_response :unprocessable_entity
    assert_nil con_tenant(empresas(:principal)) { cajas(:caja2).sesion_abierta }
  end

  test "un monto de 5,000 caracteres no desborda la cookie de sesión" do
    sesion = sesiones_caja(:abierta)
    post caja_movimientos_path(sesion), params: { movimiento: { tipo: "salida", monto: "x" * 5000, motivo: "x" } }
    assert_redirected_to caja_sesion_path(sesion)
    assert_operator flash[:alert].length, :<, 200
  end
end
