require "test_helper"

# QA caja: los montos escritos (fondo, entradas y salidas) tienen tope de negocio (Cajas::Monto::MAXIMO_CENTAVOS).
# Antes, un número fuera del rango de INTEGER de 64 bits daba 500 (ActiveModel::RangeError), y un fondo cerca del
# máximo más una entrada dejaba el turno imposible de cerrar (la caja quedaba bloqueada por una_sesion_abierta).
class CajaMontosSinTopeTest < ActionDispatch::IntegrationTest
  test "un fondo de 25 dígitos se rechaza con 422, no con 500" do
    iniciar_sesion(usuarios(:cajero))
    post caja_abrir_path(cajas(:caja2)), params: { apertura: { fondo_inicial: "9999999999999999999999999" } }
    assert_response :unprocessable_entity
    assert_select "#error-apertura", /no puede pasar de L 99,999,999.99/
    assert_nil con_tenant(empresas(:principal)) { cajas(:caja2).sesion_abierta }
  end

  test "una entrada de 25 dígitos se rechaza con un aviso, no con 500" do
    sesion = sesiones_caja(:abierta)
    iniciar_sesion(usuarios(:cajero))
    post caja_movimientos_path(sesion),
         params: { movimiento: { tipo: "entrada", monto: "9999999999999999999999999", motivo: "x" } }
    assert_redirected_to caja_sesion_path(sesion)
    assert_match(/no puede pasar de/, flash[:alert])
    assert_equal 0, con_tenant(empresas(:principal)) { sesion.movimientos_caja.count }
  end

  test "un fondo cerca del máximo de INTEGER se rechaza y la caja sigue libre" do
    iniciar_sesion(usuarios(:cajero))
    post caja_abrir_path(cajas(:caja2)), params: { apertura: { fondo_inicial: "92,233,720,368,547,758.07" } }
    assert_response :unprocessable_entity
    assert_nil con_tenant(empresas(:principal)) { cajas(:caja2).sesion_abierta }

    post caja_abrir_path(cajas(:caja2)), params: { apertura: { fondo_inicial: "100" } }
    assert turno_abierto(cajas(:caja2))
  end

  test "con fondo y entrada en el tope el turno todavía se cierra" do
    iniciar_sesion(usuarios(:cajero))
    post caja_abrir_path(cajas(:caja2)), params: { apertura: { fondo_inicial: "99,999,999.99" } }
    sesion = turno_abierto(cajas(:caja2))
    post caja_movimientos_path(sesion), params: { movimiento: { tipo: "entrada", monto: "99,999,999.99", motivo: "Cambio" } }
    assert_equal 1, con_tenant(empresas(:principal)) { sesion.movimientos_caja.count }

    post caja_cierre_path(sesion), params: conteo_params({ 100 => 1 })
    sesion.reload
    assert sesion.cerrada?, "el turno no se pudo cerrar: la caja queda bloqueada"
    assert_equal 2 * Cajas::Monto::MAXIMO_CENTAVOS, sesion.efectivo_esperado_centavos
  end

  test "el modelo rechaza montos sobre el tope aunque no pasen por el formulario" do
    con_tenant(empresas(:principal)) do
      error = assert_raises(SesionCaja::Cuadre::Error) do
        SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:cajero),
                          fondo_inicial_centavos: Cajas::Monto::MAXIMO_CENTAVOS + 1)
      end
      assert_match(/no puede pasar de/, error.message)

      movimiento = MovimientoCaja.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero), tipo: "entrada",
                                      monto_centavos: Cajas::Monto::MAXIMO_CENTAVOS + 1, motivo: "x")
      refute movimiento.save
    end
  end
end
