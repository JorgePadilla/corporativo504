require "test_helper"

# Criterio de docs/PLAN.md:
#   Caja: Conteo con faltante y con sobrante → La diferencia se guarda y aparece en el reporte por cajero
# El reporte por cajero (frente reportes) lee v_cierre_sesion: efectivo_esperado_guardado_centavos y
# diferencia_centavos por usuario_id. Aquí se comprueba lo guardado en esa vista y en la lista de cierres de caja.
# Esta prueba cubre solo "la diferencia se guarda": el criterio queda pendiente en test/criterios.yml hasta que
# reportes entregue el reporte por cajero y una prueba que lo recorra.
class FaltanteSobranteTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
  end

  test "un cierre con faltante y otro con sobrante guardan su diferencia por cajero" do
    # Turno 1: el de la cajera en la Caja 1 (fondo L 500.00) + venta en efectivo de L 43.00 = L 543.00
    faltante = sesiones_caja(:abierta)
    venta!(faltante, :efectivo, [ { producto: productos(:arroz), cantidad_milesimas: 2000 } ])

    # Turno 2: el supervisor abre la Caja 2 con L 200.00 y vende L 30.00 en efectivo = L 230.00
    iniciar_sesion(usuarios(:supervisor))
    post caja_abrir_path(cajas(:caja2)), params: { apertura: { fondo_inicial: "200" } }
    sobrante = turno_abierto(cajas(:caja2))
    venta!(sobrante, :efectivo, [ { producto: productos(:cerveza), cantidad_milesimas: 1000 } ])
    cerrar_sesion

    # La cajera cuenta L 542.50: 1 × L 500 + 2 × L 20 + 2 × L 1 + 1 × 50 ¢ → faltante de L 0.50
    iniciar_sesion(usuarios(:cajero))
    post caja_cierre_path(faltante), params: conteo_params({ 50_000 => 1, 2_000 => 2, 100 => 2, 50 => 1 })
    assert_redirected_to caja_sesion_path(faltante)
    assert_match "Faltante de L 0.50", flash[:notice]
    cerrar_sesion

    # El supervisor cuenta L 235.00: 1 × L 200 + 3 × L 10 + 1 × L 5 → sobrante de L 5.00
    iniciar_sesion(usuarios(:supervisor))
    post caja_cierre_path(sobrante), params: conteo_params({ 20_000 => 1, 1_000 => 3, 500 => 1 })
    assert_match "Sobrante de L 5.00", flash[:notice]

    faltante.reload
    assert_equal 54_300, faltante.efectivo_esperado_centavos
    assert_equal 54_250, faltante.efectivo_contado_centavos
    assert_equal(-50, faltante.diferencia_centavos)
    assert faltante.faltante?
    assert faltante.aprobacion_pendiente?

    sobrante.reload
    assert_equal 23_000, sobrante.efectivo_esperado_centavos
    assert_equal 23_500, sobrante.efectivo_contado_centavos
    assert_equal 500, sobrante.diferencia_centavos
    assert sobrante.sobrante?

    # Reporte por cajero (v_cierre_sesion, lo guardado)
    con_tenant(@empresa) do
      por_cajero = CierreSesion.where.not(cerrada_at: nil).group(:usuario_id).sum(:diferencia_centavos)
      assert_equal({ usuarios(:cajero).id => -50, usuarios(:supervisor).id => 500 }, por_cajero)
      fila = CierreSesion.find_by!(usuario_id: usuarios(:cajero).id, sesion_id: faltante.id)
      assert_equal 54_300, fila.efectivo_esperado_guardado_centavos
      assert_equal fila.diferencia_centavos, fila.efectivo_contado_centavos - fila.efectivo_esperado_guardado_centavos
    end

    # La lista de cierres muestra cada cajero con su diferencia
    get caja_root_path
    assert_response :success
    assert_select "#cierres tr", text: /María Cajera.*-L 0\.50/m
    assert_select "#cierres tr", text: /Sergio Supervisor.*L 5\.00/m
    assert_select "#por-aprobar tr", text: /María Cajera/

    # Lo que pasa después del cierre (anular una venta) no cambia el cuadre guardado de ese turno
    con_tenant(@empresa) do
      faltante.facturas.first.update!(estado: :anulada, anulada_at: Time.current, motivo_anulacion: "Error")
      assert_equal(-50, CierreSesion.find(faltante.id).diferencia_centavos)
    end

    # El supervisor aprueba el faltante
    patch caja_aprobar_cierre_path(faltante)
    assert_equal usuarios(:supervisor), faltante.reload.supervisor
    refute faltante.aprobacion_pendiente?
    get caja_root_path
    assert_select "#por-aprobar tr", text: /María Cajera/, count: 0
    assert_select "#cierres tr", text: /Faltante aprobado por Sergio Supervisor/
  end

  test "la cajera ve el resultado de su cierre, pero no el esperado (conteo a ciegas)" do
    sesion = sesiones_caja(:abierta)
    iniciar_sesion(usuarios(:cajero))

    get caja_cierre_path(sesion)
    assert_response :success
    assert_select "#efectivo-esperado", count: 0
    assert_select "#diferencia-en-vivo", count: 0

    post caja_cierre_path(sesion), params: conteo_params({ 50_000 => 1, 1_000 => 1 }) # L 510.00 contra L 500.00
    follow_redirect!
    assert_select "#diferencia", text: /Sobrante.*L 10\.00/m
    assert_select "#resultado-cierre", text: /Efectivo esperado/, count: 0
    assert_equal 1_000, sesion.reload.diferencia_centavos
  end
end
