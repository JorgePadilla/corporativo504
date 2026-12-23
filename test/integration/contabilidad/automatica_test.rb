require "test_helper"

# Pantallas de la fase 2: panel con la contabilización automática ("Contabilizar ahora"), cuadre del mes, apertura,
# cierre y reapertura de meses, y el Libro Diario resumido.
class Contabilidad::AutomaticaIntegracionTest < ActionDispatch::IntegrationTest
  include ServiciosPruebasHelper
  include ActiveSupport::Testing::TimeHelpers

  setup do
    @empresa = empresas(:principal)
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa)
    @contador = crear_contador!(@empresa)
    entrada!(productos(:arroz), 10_000)
    @factura = Ventas::Cobrar.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
                             .cobrar!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 } ], forma: :efectivo).factura
  end

  def periodo = con_tenant(@empresa) { PeriodoContable.de(@hoy) }

  test "el panel muestra lo pendiente; Contabilizar ahora lo contabiliza y el panel queda sin pendientes" do
    iniciar_sesion(@contador)
    get contabilidad_root_path
    assert_response :success
    assert_select "#pendientes", text: /Facturas emitidas: 1/
    assert_select "#aviso-apertura"

    post contabilidad_barrido_path
    assert_redirected_to contabilidad_root_path
    assert_match "2 partidas nuevas", flash[:notice]
    assert con_tenant(@empresa) { Partida.exists?(origen: @factura, evento: "emision") }
    follow_redirect!
    assert_select "#contabilizacion-automatica", text: /Nada pendiente/

    get contabilidad_partida_path(con_tenant(@empresa) { Partida.find_by!(origen: @factura) })
    assert_select "#origen-partida", text: /Facturas y notas de crédito/
  end

  test "cuadre del mes: verificaciones por empresa y por tienda; el mes en curso no se cierra todavía" do
    barrer!(@empresa)
    iniciar_sesion(@contador)
    get contabilidad_cuadre_path
    assert_response :success
    assert_select "#verificacion-partida_doble"
    assert_select "#verificacion-ventas", text: /Cuadra/
    assert_select "#verificacion-inventario", text: /Cuadra/
    assert_select "#impedimentos", text: /todavía no termina/

    get contabilidad_cuadre_path(periodo_id: periodo.id, tienda_id: tiendas(:norte).id)
    assert_response :success
    assert_select "#resultado-cuadre", text: /Tienda Norte/

    post cerrar_contabilidad_periodo_path(periodo)
    assert_redirected_to contabilidad_cuadre_path(periodo_id: periodo.id)
    assert_match "todavía no termina", flash[:alert]
    assert con_tenant(@empresa) { periodo.estado_abierto? }
  end

  test "apertura: el contador crea el borrador con lo calculado, agrega capital y lo contabiliza" do
    iniciar_sesion(@contador)
    get contabilidad_apertura_path
    assert_response :success
    assert_select "#estado-apertura"

    post contabilidad_apertura_path
    partida = con_tenant(@empresa) { Partida.tipo_apertura.sole }
    assert_redirected_to contabilidad_partida_path(partida)
    con_tenant(@empresa) do
      assert partida.estado_borrador?
      assert_equal @empresa.contabilidad_desde, partida.fecha
    end

    cuenta = ->(codigo) { con_tenant(@empresa) { CuentaContable.codigo!(codigo).id } }
    patch contabilidad_partida_path(partida), params: { contabilizar: "1", partida: {
      fecha: partida.fecha.iso8601, concepto: partida.concepto, tipo: "apertura",
      lineas_attributes: { "0" => { cuenta_contable_id: cuenta.("110101"), debe: "5,000.00", haber: "" },
                           "1" => { cuenta_contable_id: cuenta.("310101"), debe: "", haber: "5,000.00" } } } }
    assert_redirected_to contabilidad_partida_path(partida)
    assert con_tenant(@empresa) { partida.reload.estado_contabilizada? }
    get contabilidad_apertura_path
    assert_select "#estado-apertura", text: /Contabilizada/
    assert_select "#crear-apertura", count: 0
    post contabilidad_apertura_path
    assert_redirected_to contabilidad_apertura_path
    assert_match "ya está contabilizada", flash[:alert]
  end

  test "cerrar y reabrir el mes pasado: el contador cierra; reabrir es solo del admin, con motivo" do
    mes = @hoy.beginning_of_month.prev_month
    @empresa.update!(contabilidad_desde: mes)
    con_tenant(@empresa) { Contabilidad::Activacion.new(@empresa).ejecutar! }
    barrer!(@empresa)
    contabilizar!(@empresa, [ [ "110101", 50_000, 0 ], [ "310101", 0, 50_000 ] ], fecha: mes, tipo: "apertura", concepto: "Apertura")
    pasado = con_tenant(@empresa) { PeriodoContable.de(mes) }

    iniciar_sesion(@contador)
    post cerrar_contabilidad_periodo_path(pasado)
    assert_redirected_to contabilidad_periodos_path
    assert con_tenant(@empresa) { pasado.reload.estado_cerrado? }
    get contabilidad_cuadre_path(periodo_id: pasado.id)
    assert_select "#cuadre-guardado"

    post reabrir_contabilidad_periodo_path(pasado), params: { motivo: "Corrección" }
    assert_response :forbidden

    iniciar_sesion(usuarios(:admin))
    get contabilidad_periodos_path
    assert_select "#periodos form[action='#{reabrir_contabilidad_periodo_path(pasado)}']"
    post reabrir_contabilidad_periodo_path(pasado), params: { motivo: "Corrección de la planilla" }
    assert_redirected_to contabilidad_periodos_path
    assert con_tenant(@empresa) { pasado.reload.estado_abierto? }
    get contabilidad_periodos_path
    assert_select "#periodos", text: /Corrección de la planilla/
  end

  test "Libro Diario resumido por día y fuente, en pantalla y en Excel" do
    barrer!(@empresa)
    iniciar_sesion(@contador)
    get contabilidad_diario_path(vista: "resumido")
    assert_response :success
    assert_select "#diario-resumido", text: /Facturas y notas de crédito/
    assert_select "#diario-resumido", text: /Movimientos de inventario/

    get contabilidad_diario_path(vista: "resumido", format: :xlsx)
    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
  end

  test "pausada: se ve, pero no se contabiliza ni se cierra" do
    @empresa.update!(contabilidad_pausada_at: Time.current)
    iniciar_sesion(@contador)
    get contabilidad_root_path
    assert_response :success
    assert_select "#contabilizar-ahora", count: 0
    post contabilidad_barrido_path
    assert_response :forbidden
    post cerrar_contabilidad_periodo_path(periodo)
    assert_response :forbidden
    get contabilidad_cuadre_path
    assert_response :success
  end

  test "sin permiso (cajero) y otra empresa: 403 y 404" do
    iniciar_sesion(usuarios(:cajero))
    get contabilidad_cuadre_path
    assert_response :forbidden
    post contabilidad_barrido_path
    assert_response :forbidden

    otra = empresas(:secundaria)
    activar_contabilidad!(otra)
    ajeno = con_tenant(otra) { PeriodoContable.de(@hoy) }
    iniciar_sesion(@contador)
    post cerrar_contabilidad_periodo_path(ajeno)
    assert_response :not_found
    get contabilidad_cuadre_path(periodo_id: ajeno.id)
    assert_response :success
    assert_select "#resultado-cuadre", text: /#{periodo.nombre}/
  end

  test "caja chica: con la contabilidad activa el fondo no se edita en la pantalla" do
    caja = caja_chica!(tiendas(:centro), fondo: 100_000)
    iniciar_sesion(usuarios(:admin))
    patch caja_chica_path(caja), params: { caja_chica: { fondo: "1,500.00", activa: "1" } }
    assert_response :unprocessable_content
    assert_match "registre un ajuste", response.body
    assert_equal 100_000, con_tenant(@empresa) { caja.reload.fondo_centavos }
  end
end
