require "test_helper"

# QA caja: MovimientoCaja::Registro relee el estado del turno en la base, dentro de la transacción del save.
# Antes miraba el SesionCaja ya cargado: si el turno se cerraba entre cargar_sesion y el INSERT (la cajera cierra
# mientras el supervisor registra una salida en otra pestaña), la salida entraba en un turno cerrado.
# Aquí la carrera se simula con un objeto cargado antes del cierre.
class CajaMovimientoTurnoCerradoTest < ActiveSupport::TestCase
  test "un movimiento no entra en un turno que se cerró después de cargarlo" do
    con_tenant(empresas(:principal)) do
      cargada_antes = SesionCaja.find(sesiones_caja(:abierta).id)                           # request del supervisor
      SesionCaja.find(sesiones_caja(:abierta).id).cerrar!(efectivo_contado_centavos: 50_000) # la cajera cierra

      movimiento = MovimientoCaja.new(sesion_caja: cargada_antes, usuario: usuarios(:supervisor),
                                      tipo: "salida", monto_centavos: 10_000, motivo: "Retiro")
      refute movimiento.save, "se registró una salida en un turno ya cerrado"
      assert_equal [ "El turno de caja ya está cerrado." ], movimiento.errors.full_messages

      cierre = CierreSesion.find(cargada_antes.id)
      assert_equal cierre.efectivo_esperado_guardado_centavos, cierre.efectivo_esperado_calculado_centavos
    end
  end
end
