require "test_helper"

# QA caja: las notas del cierre tienen tope en el servidor (SesionCaja::Cuadre::NOTAS_MAXIMO), no solo
# maxlength="500" en el HTML.
class CajaNotasSinLimiteTest < ActionDispatch::IntegrationTest
  setup { iniciar_sesion(usuarios(:cajero)) }

  test "unas notas de 100,000 caracteres no se guardan y el formulario vuelve con el aviso" do
    sesion = sesiones_caja(:abierta)
    post caja_cierre_path(sesion), params: conteo_params({ 50_000 => 1 }, notas: "x" * 100_000)
    assert_response :unprocessable_entity
    assert_match "no pueden pasar de 500 caracteres", response.body
    sesion.reload
    assert sesion.abierta?
    assert_operator sesion.notas.to_s.length, :<=, 500
  end

  test "500 caracteres con saltos de línea del navegador (CRLF) sí se guardan" do
    sesion = sesiones_caja(:abierta)
    notas = ([ "x" * 99 ] * 5).join("\r\n") # 499 caracteres con \n, 503 con \r\n
    post caja_cierre_path(sesion), params: conteo_params({ 50_000 => 1 }, notas: notas)
    assert_redirected_to caja_sesion_path(sesion)
    assert_equal notas.gsub("\r\n", "\n"), sesion.reload.notas
  end

  test "el modelo también rechaza notas largas" do
    con_tenant(empresas(:principal)) do
      sesion = SesionCaja.find(sesiones_caja(:abierta).id)
      assert_raises(SesionCaja::Cuadre::Error) { sesion.cerrar!(efectivo_contado_centavos: 50_000, notas: "x" * 501) }
      assert sesion.reload.abierta?
    end
  end
end
