require "test_helper"

# Criterio de docs/PLAN.md: "Caja: Conteo con faltante y con sobrante → La diferencia aparece en el reporte por cajero".
# De punta a punta y sin dobles: la caja se abre por su pantalla (caja), se vende en efectivo por el cobro del POS
# (pos, Ventas::Cobrar con emisión fiscal, pago y kardex), se cierra con el conteo por denominación (caja) y el
# reporte de diferencias (reportes) muestra lo guardado de cada cajero.
class Reportes::FaltanteSobrantePorCajeroTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    # La Caja 1 trae un turno abierto en las fixtures: se quita para abrirla por la pantalla.
    sin_tenant { SesionCaja.where(id: sesiones_caja(:abierta).id).delete_all }
  end

  def abrir!(caja, fondo)
    post caja_apertura_path(caja), params: { apertura: { fondo_inicial: fondo } }
    assert_response :redirect
    turno_abierto(caja)
  end

  # El cobro real del POS (POST /pos/cajas/:caja_id/cobros → Ventas::Cobrar), en efectivo.
  def cobrar!(caja, lineas, recibido)
    antes = sin_tenant { Factura.count }
    post pos_cobros_path(caja), params: { lineas: lineas.map { |producto, cantidad| { producto_id: producto.id, cantidad: cantidad, descuento: "" } },
                                          forma: "efectivo", efectivo_recibido: recibido }
    assert_response :see_other
    assert_equal antes + 1, sin_tenant { Factura.count }, "el cobro no emitió la factura"
    sin_tenant { Factura.order(:id).last }
  end

  def cerrar!(sesion, conteo, aviso)
    post caja_cierre_path(sesion), params: conteo_params(conteo)
    assert_redirected_to caja_sesion_path(sesion)
    assert_match aviso, flash[:notice]
    follow_redirect! # como el navegador: el aviso se muestra en el turno y no queda pendiente para otra sesión
    assert_response :success
  end

  def filas(selector) = css_select("#{selector} tbody tr").map { |tr| tr.css("td").map { |td| td.text.squish } }

  test "faltante y sobrante de cada cajero aparecen en el reporte por cajero con lo guardado al cerrar" do
    # Turno 1 de la cajera: fondo L 500.00 + 2 arroz (L 43.00) = L 543.00; cuenta L 540.00 → faltante de L 3.00
    iniciar_sesion(usuarios(:cajero))
    turno1 = abrir!(cajas(:caja1), "500")
    factura = cobrar!(cajas(:caja1), [ [ productos(:arroz), "2" ] ], "50")
    assert_equal [ 4_300, 700 ], sin_tenant { [ factura.total_centavos, factura.pagos.sole.vuelto_centavos ] }
    cerrar!(turno1, { 50_000 => 1, 2_000 => 2 }, "Faltante de L 3.00")

    # Turno 2 de la cajera en la misma caja: L 100.00 + 2 cervezas (L 60.00) = L 160.00; cuenta L 161.00 → sobrante L 1.00
    turno2 = abrir!(cajas(:caja1), "100")
    cobrar!(cajas(:caja1), [ [ productos(:cerveza), "2" ] ], "100")
    cerrar!(turno2, { 10_000 => 1, 5_000 => 1, 1_000 => 1, 100 => 1 }, "Sobrante de L 1.00")
    cerrar_sesion

    # El supervisor en la Caja 2: L 200.00 + 1.5 lb de frijol (L 42.00) + 1 cerveza (L 30.00) = L 272.00;
    # cuenta L 275.50 → sobrante de L 3.50
    iniciar_sesion(usuarios(:supervisor))
    turno3 = abrir!(cajas(:caja2), "200")
    cobrar!(cajas(:caja2), [ [ productos(:frijol), "1.5" ], [ productos(:cerveza), "1" ] ], "100")
    cerrar!(turno3, { 20_000 => 1, 5_000 => 1, 2_000 => 1, 500 => 1, 50 => 1 }, "Sobrante de L 3.50")
    cerrar_sesion

    # Lo guardado al cerrar (caja)
    guardado = sin_tenant { [ turno1, turno2, turno3 ].map { |t| t.reload.slice(:efectivo_esperado_centavos, :efectivo_contado_centavos, :diferencia_centavos).values } }
    assert_equal [ [ 54_300, 54_000, -300 ], [ 16_000, 16_100, 100 ], [ 27_200, 27_550, 350 ] ], guardado

    # Otra empresa también cierra con faltante: no aparece en el reporte de la principal.
    iniciar_sesion(usuarios(:cajero_segunda))
    cerrar!(sesiones_caja(:segunda_abierta), { 10_000 => 1, 5_000 => 1 }, "Faltante de L 50.00")
    cerrar_sesion

    # El reporte por cajero (reportes), con el admin
    iniciar_sesion(usuarios(:admin))
    get reportes_diferencias_path(periodo: "dia")
    assert_response :success
    assert_equal [ [ "María Cajera", "2", "-L 3.00", "L 1.00", "-L 2.00" ],
                   [ "Sergio Supervisor", "1", "L 0.00", "L 3.50", "L 3.50" ] ], filas("#por-cajero")
    assert_select "#totales-diferencias", text: /Faltantes\s*-L 3\.00/
    assert_select "#totales-diferencias", text: /Sobrantes\s*L 4\.50/
    assert_select "#totales-diferencias", text: /Neto\s*L 1\.50/
    turnos = filas("#turnos-cerrados")
    assert_equal [ [ "María Cajera", "L 160.00", "L 161.00", "L 1.00" ], [ "María Cajera", "L 543.00", "L 540.00", "-L 3.00" ],
                   [ "Sergio Supervisor", "L 272.00", "L 275.50", "L 3.50" ] ],
                 turnos.map { |_caja, cajero, _cierre, *cifras| [ cajero, *cifras ] }.sort
    assert_respuesta_aislada(usuarios(:cajero_segunda).nombre, cajas(:caja_segunda).nombre)

    # El cierre diario también lleva la diferencia de cada turno.
    get reportes_cierre_path(periodo: "dia")
    assert_select "#turnos tbody tr", text: /María Cajera.*-L 3\.00/m
    assert_select "#turnos tbody tr", text: /Sergio Supervisor.*L 3\.50/m

    # Y el supervisor lo ve igual (lo limita su tienda, que es la de las dos cajas).
    cerrar_sesion
    iniciar_sesion(usuarios(:supervisor))
    get reportes_diferencias_path(periodo: "dia")
    assert_equal [ "María Cajera", "Sergio Supervisor" ], filas("#por-cajero").map(&:first)
  end
end
