require "test_helper"

# Hallazgo de QA: PATCH .../estado alternaba (activo = !activo). Una segunda petición (página vieja, otra pestaña,
# dos admins, reintento) deshacía la primera sin avisar. Ahora el formulario manda el estado deseado y, sin él,
# la petición solo puede dar de baja (nunca reactiva por accidente).
class Admin::QaEstadoDobleEnvioTest < ActionDispatch::IntegrationTest
  test "dar de baja un CAI dos veces no lo reactiva" do
    iniciar_sesion(usuarios(:admin))
    2.times { patch estado_admin_cai_rango_path(cai_rangos(:caja2_factura)) }
    refute sin_tenant { cai_rangos(:caja2_factura).reload.activo }, "el segundo envío reactivó el rango CAI"

    2.times { patch estado_admin_cai_rango_path(cai_rangos(:caja2_factura)), params: { activo: "0" } }
    refute sin_tenant { cai_rangos(:caja2_factura).reload.activo }
    follow_redirect!
    assert_select "#flash", /ya estaba dado de baja/
  end

  test "desactivar una membresía dos veces no la reactiva" do
    iniciar_sesion(usuarios(:admin))
    2.times { patch estado_admin_membresia_path(membresias(:cajero)) }
    refute membresias(:cajero).reload.activa, "el segundo envío reactivó la membresía"

    2.times { patch estado_admin_membresia_path(membresias(:cajero)), params: { activa: "0" } }
    refute membresias(:cajero).reload.activa
    follow_redirect!
    assert_select "#flash", /ya estaba desactivada/
  end

  test "desactivar una empresa dos veces no la reactiva" do
    iniciar_sesion(usuarios(:plataforma))
    2.times { patch estado_plataforma_empresa_path(empresas(:secundaria)) }
    refute empresas(:secundaria).reload.activa, "el segundo envío reactivó la empresa"

    2.times { patch estado_plataforma_empresa_path(empresas(:secundaria)), params: { activa: "0" } }
    refute empresas(:secundaria).reload.activa
    follow_redirect!
    assert_select "#flash", /ya estaba desactivada/
  end

  test "reactivar dos veces deja el registro activo" do
    iniciar_sesion(usuarios(:admin))
    patch estado_admin_cai_rango_path(cai_rangos(:caja2_factura)), params: { activo: "0" }
    2.times { patch estado_admin_cai_rango_path(cai_rangos(:caja2_factura)), params: { activo: "1" } }
    assert sin_tenant { cai_rangos(:caja2_factura).reload.activo }

    patch estado_admin_membresia_path(membresias(:cajero)), params: { activa: "0" }
    2.times { patch estado_admin_membresia_path(membresias(:cajero)), params: { activa: "1" } }
    assert membresias(:cajero).reload.activa
  end
end
