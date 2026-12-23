require "test_helper"

# Pantallas de la fase 1: partidas manuales (borrador → contabilizar → reversión), catálogo, cuentas de enlace y los
# libros (Diario, Mayor, Balanza) en HTML, Excel y PDF.
class Contabilidad::LibroMayorIntegracionTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa)
    @contador = crear_contador!(@empresa)
  end

  def cuenta(codigo) = con_tenant(@empresa) { CuentaContable.codigo!(codigo) }

  def lineas(*pares)
    pares.each_with_index.to_h do |(codigo, debe, haber), i|
      [ i.to_s, { cuenta_contable_id: cuenta(codigo).id, debe: debe, haber: haber, descripcion: "" } ]
    end
  end

  test "el contador escribe un borrador, lo contabiliza y lo revierte" do
    iniciar_sesion(@contador)
    get new_contabilidad_partida_path
    assert_response :success
    assert_select "#form-partida select[name='partida[lineas_attributes][0][cuenta_contable_id]']"

    post contabilidad_partidas_path, params: { partida: { fecha: @hoy.iso8601, concepto: "Aporte de capital", tipo: "apertura",
                                                          lineas_attributes: lineas([ "110101", "1,500.00", "" ], [ "310101", "", "1500" ]).merge("2" => { cuenta_contable_id: "", debe: "", haber: "" }) } }
    partida = con_tenant(@empresa) { Partida.order(:id).last }
    assert_redirected_to contabilidad_partida_path(partida)
    con_tenant(@empresa) do
      assert partida.estado_borrador?
      assert partida.tipo_apertura?
      assert_equal [ 150_000, 150_000 ], [ partida.total_debe, partida.total_haber ]
      assert_equal @contador, partida.usuario
    end

    post contabilizar_contabilidad_partida_path(partida)
    assert_redirected_to contabilidad_partida_path(partida)
    assert con_tenant(@empresa) { partida.reload.estado_contabilizada? }

    get edit_contabilidad_partida_path(partida)
    assert_response :forbidden, "contabilizada no se edita"

    post revertir_contabilidad_partida_path(partida), params: { motivo: "Monto equivocado" }
    reversion = con_tenant(@empresa) { partida.reload.reversion }
    assert_redirected_to contabilidad_partida_path(reversion)
    follow_redirect!
    assert_select "#datos-partida", text: /Revierte la partida/
  end

  test "guardar y contabilizar una partida que no cuadra deja el borrador con el aviso" do
    iniciar_sesion(usuarios(:admin))
    post contabilidad_partidas_path, params: { contabilizar: "1", partida: { fecha: @hoy.iso8601, concepto: "Descuadrada",
                                                                            lineas_attributes: lineas([ "110101", "100", "" ], [ "310101", "", "90" ]) } }
    partida = con_tenant(@empresa) { Partida.order(:id).last }
    assert_redirected_to contabilidad_partida_path(partida)
    assert_match "no cuadra", flash[:alert]
    assert con_tenant(@empresa) { partida.reload.estado_borrador? }
  end

  test "una línea con debe y haber, o un monto mal escrito, no se guarda" do
    iniciar_sesion(usuarios(:admin))
    assert_no_difference -> { con_tenant(@empresa) { Partida.count } } do
      post contabilidad_partidas_path, params: { partida: { fecha: @hoy.iso8601, concepto: "Mala",
                                                            lineas_attributes: lineas([ "110101", "100", "100" ], [ "310101", "1,5", "" ]) } }
    end
    assert_response :unprocessable_content
    assert_select "#errores"
  end

  test "Diario, Mayor y Balanza en HTML, Excel y PDF" do
    contabilizar!(@empresa, [ [ "110101", 50_000, 0 ], [ "310101", 0, 50_000 ] ], concepto: "Capital inicial")
    iniciar_sesion(@contador)

    get contabilidad_diario_path
    assert_response :success
    assert_select "#diario", text: /Capital inicial/
    get contabilidad_mayor_path(cuenta_id: cuenta("110101").id)
    assert_select "#movimientos-mayor", text: /L 500.00/
    get contabilidad_balanza_path
    assert_select "#cuadre-balanza", text: /Cuadra/

    [ contabilidad_diario_path(format: :xlsx), contabilidad_mayor_path(cuenta_id: cuenta("110101").id, format: :xlsx),
      contabilidad_balanza_path(format: :xlsx) ].each do |ruta|
      get ruta
      assert_response :success, ruta
      assert_equal "PK", response.body[0, 2], ruta
    end
    [ contabilidad_diario_path(format: :pdf), contabilidad_mayor_path(format: :pdf), contabilidad_balanza_path(format: :pdf) ].each do |ruta|
      get ruta
      assert_response :success, ruta
      assert_equal "%PDF", response.body[0, 4], ruta
    end
  end

  test "catálogo, cuentas de enlace y meses" do
    iniciar_sesion(@contador)
    get contabilidad_cuentas_path
    assert_select "#catalogo", text: /Caja general/

    post contabilidad_cuentas_path, params: { cuenta_contable: { codigo: "610120", nombre: "Seguridad privada", acepta_movimiento: "1", activa: "1" } }
    assert_redirected_to contabilidad_cuentas_path
    nueva = cuenta("610120")
    assert_equal "6101", con_tenant(@empresa) { nueva.padre.codigo }

    patch contabilidad_actualizar_enlaces_path, params: { enlaces: { otros_gastos: nueva.id }, categorias: { otro: nueva.id } }
    assert_redirected_to contabilidad_enlaces_path
    con_tenant(@empresa) do
      assert_equal nueva, CuentaEnlace.cuenta!(:otros_gastos)
      assert_equal nueva, CategoriaGasto.find_by!(codigo: "otro").cuenta_contable
    end

    patch contabilidad_actualizar_enlaces_path, params: { enlaces: { caja: cuenta("1101").id } }
    assert_response :unprocessable_content, "una cuenta de grupo no sirve de enlace"

    get contabilidad_periodos_path
    assert_select "#periodos tbody tr", 1
  end

  test "pausada: se ve todo pero no se registra nada" do
    partida = contabilizar!(@empresa, [ [ "110101", 100, 0 ], [ "310101", 0, 100 ] ])
    @empresa.update!(contabilidad_pausada_at: Time.current)
    iniciar_sesion(usuarios(:admin))

    [ contabilidad_partidas_path, contabilidad_partida_path(partida), contabilidad_diario_path, contabilidad_cuentas_path ].each do |ruta|
      get ruta
      assert_response :success, ruta
    end
    get new_contabilidad_partida_path
    assert_response :forbidden
    post revertir_contabilidad_partida_path(partida), params: { motivo: "x" }
    assert_response :forbidden
    post contabilidad_cuentas_path, params: { cuenta_contable: { codigo: "610121", nombre: "X" } }
    assert_response :forbidden
  end

  test "sin permiso de contabilidad: 403 en todo el frente" do
    iniciar_sesion(usuarios(:supervisor))
    [ contabilidad_partidas_path, contabilidad_diario_path, contabilidad_mayor_path, contabilidad_balanza_path,
      contabilidad_cuentas_path, contabilidad_enlaces_path, contabilidad_periodos_path, new_contabilidad_partida_path ].each do |ruta|
      get ruta
      assert_response :forbidden, ruta
    end
  end

  test "aislamiento: los libros no muestran ni abren partidas de otra empresa" do
    otra = empresas(:secundaria)
    activar_contabilidad!(otra)
    ajena = contabilizar!(otra, [ [ "110101", 100, 0 ], [ "310101", 0, 100 ] ], concepto: "Partida de la otra empresa")
    iniciar_sesion(usuarios(:admin))

    get contabilidad_diario_path
    assert_respuesta_aislada("Partida de la otra empresa")
    get contabilidad_partidas_path
    assert_respuesta_aislada("Partida de la otra empresa")
    get contabilidad_partida_path(ajena)
    assert_response :not_found
  end
end
