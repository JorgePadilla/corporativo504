require "test_helper"

class SeguridadAutoaprobacionCierreTest < ActionDispatch::IntegrationTest
  test "un supervisor no aprueba la diferencia de su propio cierre" do
    sesion = ActsAsTenant.with_tenant(empresas(:principal)) do
      s = SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:supervisor), fondo_inicial_centavos: 50_000)
      s.cerrar!(efectivo_contado_centavos: 10_000, notas: "")
      s
    end
    assert sesion.reload.aprobacion_pendiente?

    iniciar_sesion(usuarios(:supervisor))
    patch caja_aprobar_cierre_path(sesion)

    assert_nil sesion.reload.supervisor_id, "el supervisor aprobó el faltante de su propio turno"
  end
end
