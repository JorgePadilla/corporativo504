require "test_helper"

# Diferencias de caja por cajero: usan lo que caja guardó al cerrar (diferencia_centavos), no el esperado en vivo.
class Reportes::DiferenciasCajaTest < ActionDispatch::IntegrationTest
  FECHA = Date.new(2026, 12, 5)

  setup do
    @empresa = empresas(:principal)
    # Turno de la cajera (caja1): faltante de L 12.50, cerrado el sábado 5 a las 20:00 en Honduras.
    @factura = crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2000 } ],
                                pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: Time.utc(2026, 12, 5, 18))
    cerrar!(sesiones_caja(:abierta), contado: 50_000 + 4_300 - 1_250, cerrada_at: Time.utc(2026, 12, 6, 2))
    # Turno del supervisor (caja2): sobrante de L 5.00 el mismo día.
    otro = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja2), usuario: usuarios(:supervisor), fondo_inicial_centavos: 10_000) }
    cerrar!(otro, contado: 10_500, cerrada_at: Time.utc(2026, 12, 5, 23))
    # Turno cerrado el domingo 6 a las 00:30 en Honduras: otro día.
    otro_dia = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja2), usuario: usuarios(:cajero), fondo_inicial_centavos: 1_000) }
    cerrar!(otro_dia, contado: 300, cerrada_at: Time.utc(2026, 12, 6, 6, 30))
  end

  test "faltantes y sobrantes por cajero del día, con lo guardado al cerrar" do
    # Una anulación después del cierre cambia el calculado, no la diferencia guardada del turno.
    con_tenant(@empresa) { @factura.update!(estado: :anulada, anulada_at: Time.current, motivo_anulacion: "Error") }

    iniciar_sesion(usuarios(:supervisor))
    get reportes_diferencias_path(periodo: "dia", fecha: FECHA.iso8601)

    assert_response :success
    assert_select "#por-cajero tbody tr", 2
    assert_select "#por-cajero tbody tr:first-child", /#{usuarios(:cajero).nombre}.*1.*-L 12\.50/m
    assert_select "#por-cajero tbody tr", /#{usuarios(:supervisor).nombre}.*L 5\.00/m
    assert_select "#totales-diferencias", /-L 12\.50/
    assert_select "#turnos-cerrados tbody tr", 2

    get reportes_diferencias_path(periodo: "semana", fecha: FECHA.iso8601)
    assert_select "#por-cajero tbody tr:first-child", /#{usuarios(:cajero).nombre}.*2.*-L 19\.50/m

    get reportes_diferencias_path(periodo: "dia", fecha: FECHA.iso8601, format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    get reportes_diferencias_path(periodo: "dia", fecha: FECHA.iso8601, format: :xlsx)
    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
  end

  test "el reporte por cajero suma las diferencias guardadas" do
    con_tenant(@empresa) do
      reporte = Reportes::DiferenciasCaja.new(rango: Reportes::Periodo.semana(FECHA), tiendas: Tienda.all)
      cajera = reporte.por_cajero.find { |c| c.usuario == usuarios(:cajero) }

      assert_equal 2, cajera.turnos
      assert_equal(-1_950, cajera.faltante)
      assert_equal 0, cajera.sobrante
      assert_equal(-1_950 + 500, reporte.neto)
      assert_equal SesionCaja.cerradas.sum(:diferencia_centavos), reporte.neto
    end
  end

  test "aislamiento: los turnos de otra empresa no aparecen" do
    con_tenant(empresas(:secundaria)) do
      sesiones_caja(:segunda_abierta).update!(cerrada_at: Time.utc(2026, 12, 5, 22), efectivo_esperado_centavos: 20_000,
                                              efectivo_contado_centavos: 19_000, diferencia_centavos: -1_000)
    end
    iniciar_sesion(usuarios(:admin))
    get reportes_diferencias_path(periodo: "dia", fecha: FECHA.iso8601)

    assert_respuesta_aislada(usuarios(:cajero_segunda).nombre, cajas(:caja_segunda).nombre)
  end

  private
    # Lo que hace el frente caja al cerrar: guarda el esperado calculado, el contado y la diferencia.
    def cerrar!(sesion, contado:, cerrada_at:)
      con_tenant(@empresa) do
        esperado = CierreSesion.find(sesion.id).efectivo_esperado_calculado_centavos
        sesion.update!(cerrada_at: cerrada_at, efectivo_esperado_centavos: esperado, efectivo_contado_centavos: contado,
                       diferencia_centavos: contado - esperado)
      end
    end
end
