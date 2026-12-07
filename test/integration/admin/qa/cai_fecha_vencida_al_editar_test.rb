require "test_helper"

# Hallazgo de QA: CaiRango::Administracion validaba la fecha límite solo en registros nuevos: al editar se
# guardaba una fecha ya pasada (el rango quedaba vencido por un error de captura, sin aviso).
class Admin::QaCaiFechaVencidaAlEditarTest < ActionDispatch::IntegrationTest
  test "editar un rango CAI rechaza una fecha límite ya pasada" do
    iniciar_sesion(usuarios(:admin))
    patch admin_cai_rango_path(cai_rangos(:caja2_factura)), params: { cai_rango: { fecha_limite: Date.current - 5 } }
    assert_response :unprocessable_content
    assert_operator sin_tenant { cai_rangos(:caja2_factura).reload.fecha_limite }, :>=, Date.current
  end

  test "editar otro dato de un rango ya vencido no exige cambiar la fecha" do
    iniciar_sesion(usuarios(:admin))
    vencido = cai_rangos(:caja_norte_vencido)
    fecha = sin_tenant { vencido.reload.fecha_limite }
    assert_operator fecha, :<, Date.current

    patch admin_cai_rango_path(vencido), params: { cai_rango: { rango_final: sin_tenant { vencido.rango_final } + 1 } }
    assert_redirected_to admin_cai_rangos_path
    assert_equal fecha, sin_tenant { vencido.reload.fecha_limite }
  end
end
