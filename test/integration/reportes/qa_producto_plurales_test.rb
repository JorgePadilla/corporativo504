require "test_helper"

# Detalles de las KPI armados con "#{n} facturas" / "#{n} turnos" sin pluralize: con 1 dice "1 facturas", "1 turnos cerrados".
class QaProductoPluralesTest < ActionDispatch::IntegrationTest
  setup do
    crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ])
  end

  test "el cierre con una factura dice '1 factura'" do
    iniciar_sesion(usuarios(:admin))
    get reportes_cierre_path
    assert_response :success
    assert_no_match(/\b1 facturas\b/, response.body)
  end

  test "diferencias con un turno cerrado dice '1 turno cerrado'" do
    con_tenant(empresas(:principal)) { sesiones_caja(:abierta).cerrar!(efectivo_contado_centavos: 52_150, notas: "") }
    iniciar_sesion(usuarios(:admin))
    get reportes_diferencias_path
    assert_response :success
    assert_no_match(/\b1 turnos\b/, response.body)
  end
end
