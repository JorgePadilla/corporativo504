require "test_helper"

# QA caja: una salida mayor que el efectivo que debería haber en la gaveta no se registra. Antes se aceptaba: el
# esperado quedaba negativo y un conteo de L 0.00 se registraba como "Sobrante", escondiendo un retiro imposible.
class CajaSalidaMayorQueGavetaTest < ActionDispatch::IntegrationTest
  test "no se registra una salida mayor que el efectivo esperado del turno" do
    sesion = sesiones_caja(:abierta) # caja1, fondo L 500.00, sin ventas
    iniciar_sesion(usuarios(:supervisor))

    post caja_movimientos_path(sesion), params: { movimiento: { tipo: "salida", monto: "10,000", motivo: "Retiro" } }
    assert_redirected_to caja_sesion_path(sesion)
    assert_equal "La salida es mayor que el efectivo que debería haber en la caja.", flash[:alert]
    assert_equal 0, con_tenant(empresas(:principal)) { sesion.movimientos_caja.count },
                 "se aceptó una salida de L 10,000.00 con L 500.00 en la gaveta"

    post caja_cierre_path(sesion), params: conteo_params({})
    sesion.reload
    assert sesion.cerrada?
    assert_operator sesion.efectivo_esperado_centavos, :>=, 0
    refute sesion.sobrante?, "una gaveta vacía no puede cerrar con sobrante"
  end

  test "una salida igual al efectivo esperado sí se registra (la gaveta queda en cero)" do
    sesion = sesiones_caja(:abierta)
    iniciar_sesion(usuarios(:supervisor))

    post caja_movimientos_path(sesion), params: { movimiento: { tipo: "salida", monto: "500", motivo: "Retiro" } }
    assert_equal "Salida de L 500.00 registrada.", flash[:notice]
    post caja_movimientos_path(sesion), params: { movimiento: { tipo: "salida", monto: "0.01", motivo: "Retiro" } }
    assert flash[:alert].present?
    assert_equal 0, con_tenant(empresas(:principal)) { sesion.efectivo_esperado_actual_centavos }
  end

  test "las entradas y las ventas en efectivo cuentan para cubrir la salida" do
    sesion = sesiones_caja(:abierta)
    venta!(sesion, :efectivo, [ { producto: productos(:arroz), cantidad_milesimas: 2000 } ]) # L 43.00 en efectivo
    con_tenant(empresas(:principal)) do
      MovimientoCaja.registrar!(sesion_caja: sesion, tipo: :entrada, monto_centavos: 10_000, motivo: "Cambio",
                                usuario: usuarios(:cajero))
      MovimientoCaja.registrar!(sesion_caja: sesion, tipo: :salida, monto_centavos: 64_300, motivo: "Retiro",
                                usuario: usuarios(:cajero))
      assert_equal 0, sesion.efectivo_esperado_actual_centavos
    end
  end
end
