require "test_helper"

# Consola plataforma, pestaña "Suscripción": estado, alta, edición, suspender/reactivar y "Registrar pago" (USD).
# Solo el usuario plataforma; los roles de empresa reciben 403 sin saber si la empresa existe.
class Plataforma::SuscripcionesTest < ActionDispatch::IntegrationTest
  HOY = Date.new(2026, 12, 10)

  setup do
    travel_to Time.zone.local(2026, 12, 10, 9, 0)
    @empresa = empresas(:principal)
  end

  def crear_suscripcion(empresa = @empresa, **datos)
    Suscripcion.create!({ empresa: empresa, prueba_hasta: HOY + 4, monto_mensual_centavos: 2_500 }.merge(datos))
  end

  def token_del_formulario
    css_select("#form-pago-suscripcion input[name='pago[token]']").first["value"]
  end

  def datos_pago(token, **cambios)
    { pago: { monto: "25.00", meses: "1", metodo: "deposito", referencia: "DEP-77", nota: "", pagado_el: HOY.iso8601,
              token: token }.merge(cambios) }
  end

  test "empresa sin suscripción: sale 'Sin control' y se crea con 14 días de prueba" do
    iniciar_sesion(usuarios(:plataforma))
    get plataforma_empresa_suscripcion_path(@empresa)
    assert_response :success
    assert_select "#estado-suscripcion", /Sin control/
    assert_select "#pestanas-empresa a[aria-current=page]", "Suscripción"
    assert_select "#crear-suscripcion[href=?]", new_plataforma_empresa_suscripcion_path(@empresa)

    get new_plataforma_empresa_suscripcion_path(@empresa)
    assert_select "input[name='suscripcion[dias_prueba]'][value='14']"

    post plataforma_empresa_suscripcion_path(@empresa),
         params: { suscripcion: { dias_prueba: "14", monto_mensual: "US$ 25.50", ciclo_meses: "12", notas: "Pago anual" } }
    assert_redirected_to plataforma_empresa_suscripcion_path(@empresa)
    s = @empresa.reload.suscripcion
    assert_equal [ HOY + 14, nil, 2_550, 12, "Pago anual" ], s.values_at(:prueba_hasta, :pagado_hasta, :monto_mensual_centavos, :ciclo_meses, :notas)
    assert_kind_of Integer, s.monto_mensual_centavos

    # Doble envío del alta: no crea otra ni da error.
    post plataforma_empresa_suscripcion_path(@empresa), params: { suscripcion: { dias_prueba: "14", monto_mensual: "25", ciclo_meses: "1" } }
    assert_redirected_to plataforma_empresa_suscripcion_path(@empresa)
    assert_equal 1, Suscripcion.where(empresa: @empresa).count
    get new_plataforma_empresa_suscripcion_path(@empresa)
    assert_redirected_to plataforma_empresa_suscripcion_path(@empresa)

    follow_redirect!
    assert_select "#estado-suscripcion", /Prueba/
    assert_select "#kpi-vence", /24\/12\/2026/
    assert_select "#kpi-monto", /US\$ 25\.50/
    assert_select "#kpi-ciclo", /Anual/
    assert_select "#form-pago-suscripcion input[name='pago[meses]'][value='12']"
    assert_select "#form-pago-suscripcion input[name='pago[pagado_el]'][value=?]", HOY.iso8601
  end

  test "alta con datos malos vuelve al formulario con los errores" do
    iniciar_sesion(usuarios(:plataforma))
    post plataforma_empresa_suscripcion_path(@empresa), params: { suscripcion: { dias_prueba: "-3", monto_mensual: "1,5", ciclo_meses: "6" } }
    assert_response :unprocessable_content
    assert_select "#errores", /días de prueba/
    assert_select "#errores", /Monto no válido/
    assert_nil @empresa.reload.suscripcion
  end

  test "muestra el estado: activa, por vencer, vencida en gracia y suspendida" do
    s = crear_suscripcion(pagado_hasta: HOY + 30)
    iniciar_sesion(usuarios(:plataforma))
    { HOY + 30 => /Activa/, HOY + 7 => /Por vencer/, HOY - 5 => /Vencida \(en gracia\)/, HOY - 6 => /Vencida/ }.each do |fecha, texto|
      s.update!(pagado_hasta: fecha)
      get plataforma_empresa_suscripcion_path(@empresa)
      assert_select "#estado-suscripcion", texto
    end
    assert_select "#kpi-dias", /Venció hace 6 días/
    s.update!(suspendida_manual: true)
    get plataforma_empresa_suscripcion_path(@empresa)
    assert_select "#estado-suscripcion", /Suspendida/
  end

  test "registrar pago: mueve la fecha desde el vencimiento y el doble envío no duplica" do
    crear_suscripcion(pagado_hasta: HOY + 10)
    iniciar_sesion(usuarios(:plataforma))
    get plataforma_empresa_suscripcion_path(@empresa)
    token = token_del_formulario

    post plataforma_empresa_suscripcion_pagos_path(@empresa), params: datos_pago(token, meses: "3")
    assert_redirected_to plataforma_empresa_suscripcion_path(@empresa)
    assert_match "Pago de US$ 25.00 registrado", flash[:notice]
    assert_equal HOY + 10 + 3.months, @empresa.suscripcion.reload.pagado_hasta

    assert_no_difference(-> { PagoSuscripcion.count }) do
      post plataforma_empresa_suscripcion_pagos_path(@empresa), params: datos_pago(token, meses: "3")
    end
    assert_match "ya estaba registrado", flash[:notice]
    assert_equal HOY + 10 + 3.months, @empresa.suscripcion.reload.pagado_hasta

    pago = PagoSuscripcion.sole
    assert_equal [ 2_500, 3, "deposito", "DEP-77", usuarios(:plataforma).id ], pago.values_at(:monto_centavos, :meses, :metodo, :referencia, :registrado_por_id)
    follow_redirect!
    assert_select "#pagos-suscripcion", /DEP-77/
    assert_select "#pagos-suscripcion", /Depósito/
  end

  test "registrar pago con la suscripción vencida: cuenta desde hoy" do
    crear_suscripcion(pagado_hasta: HOY - 40)
    iniciar_sesion(usuarios(:plataforma))
    get plataforma_empresa_suscripcion_path(@empresa)
    post plataforma_empresa_suscripcion_pagos_path(@empresa), params: datos_pago(token_del_formulario, meses: "1")
    assert_equal HOY + 1.month, @empresa.suscripcion.reload.pagado_hasta
  end

  test "pago con datos malos: 422 con lo escrito, sin registrar" do
    crear_suscripcion
    iniciar_sesion(usuarios(:plataforma))
    get plataforma_empresa_suscripcion_path(@empresa)
    token = token_del_formulario

    post plataforma_empresa_suscripcion_pagos_path(@empresa), params: datos_pago(token, monto: "25,5", meses: "0")
    assert_response :unprocessable_content
    assert_select "#errores", /Monto no válido/
    assert_select "#errores", /meses que cubre van de 1 a 24/
    assert_select "#form-pago-suscripcion input[name='pago[monto]'][value='25,5']"

    post plataforma_empresa_suscripcion_pagos_path(@empresa), params: datos_pago(token, metodo: "bitcoin")
    assert_response :unprocessable_content
    assert_select "#errores", /Método/

    post plataforma_empresa_suscripcion_pagos_path(@empresa), params: datos_pago("alterado")
    assert_response :unprocessable_content
    assert_select "#errores", /no es válido/
    assert_equal 0, PagoSuscripcion.count

    # Después del error el mismo token sigue sirviendo: no se registró nada.
    post plataforma_empresa_suscripcion_pagos_path(@empresa), params: datos_pago(token)
    assert_redirected_to plataforma_empresa_suscripcion_path(@empresa)
    assert_equal 1, PagoSuscripcion.count
  end

  test "el token de una empresa no sirve para la suscripción de otra (aislamiento)" do
    crear_suscripcion
    ajena = crear_suscripcion(empresas(:secundaria))
    iniciar_sesion(usuarios(:plataforma))
    get plataforma_empresa_suscripcion_path(@empresa)

    post plataforma_empresa_suscripcion_pagos_path(empresas(:secundaria)), params: datos_pago(token_del_formulario)
    assert_response :unprocessable_content
    assert_equal [ 0, nil ], [ PagoSuscripcion.count, ajena.reload.pagado_hasta ]
  end

  test "editar la suscripción" do
    crear_suscripcion
    iniciar_sesion(usuarios(:plataforma))
    get edit_plataforma_empresa_suscripcion_path(@empresa)
    assert_select "input[name='suscripcion[monto_mensual]'][value='25.00']"

    patch plataforma_empresa_suscripcion_path(@empresa),
          params: { suscripcion: { prueba_hasta: (HOY + 30).iso8601, monto_mensual: "40", ciclo_meses: "1", notas: "Subió de plan" } }
    assert_redirected_to plataforma_empresa_suscripcion_path(@empresa)
    assert_equal [ HOY + 30, 4_000, "Subió de plan" ], @empresa.suscripcion.reload.values_at(:prueba_hasta, :monto_mensual_centavos, :notas)

    patch plataforma_empresa_suscripcion_path(@empresa), params: { suscripcion: { prueba_hasta: "mañana", monto_mensual: "40.123" } }
    assert_response :unprocessable_content
    assert_select "#errores", /fecha/
    assert_equal 4_000, @empresa.suscripcion.reload.monto_mensual_centavos
  end

  test "suspender y reactivar solo marcan, y repetir no deshace" do
    s = crear_suscripcion
    iniciar_sesion(usuarios(:plataforma))
    2.times { patch suspender_plataforma_empresa_suscripcion_path(@empresa) }
    assert s.reload.suspendida_manual
    assert_match "ya estaba suspendida", flash[:notice]
    follow_redirect!
    assert_select "#estado-suscripcion", /Suspendida/
    assert_select "#accion-reactivar"

    2.times { patch reactivar_plataforma_empresa_suscripcion_path(@empresa) }
    refute s.reload.suspendida_manual
    assert_match "no estaba suspendida", flash[:notice]
  end

  test "sin suscripción: editar, suspender y pagar llevan a la pestaña sin crear nada" do
    iniciar_sesion(usuarios(:plataforma))
    get edit_plataforma_empresa_suscripcion_path(@empresa)
    assert_redirected_to plataforma_empresa_suscripcion_path(@empresa)
    patch suspender_plataforma_empresa_suscripcion_path(@empresa)
    assert_redirected_to plataforma_empresa_suscripcion_path(@empresa)
    post plataforma_empresa_suscripcion_pagos_path(@empresa), params: datos_pago("x")
    assert_redirected_to plataforma_empresa_suscripcion_path(@empresa)
    assert_equal [ 0, 0 ], [ Suscripcion.count, PagoSuscripcion.count ]
  end

  test "cada rol de empresa recibe 403 en todas las rutas, exista o no la empresa, y nada cambia" do
    s = crear_suscripcion
    roles = { admin: nil, supervisor: nil, cajero: nil, bodeguero: nil, dueno: empresas(:principal) }
    roles.each do |usuario, empresa|
      iniciar_sesion(usuarios(usuario), empresa: empresa)
      get plataforma_empresa_suscripcion_path(@empresa) # consume el aviso de la selección de empresa (flash)
      [ @empresa.id, 999_999_999 ].each do |empresa_id|
        cuerpos = [
          [ :get, plataforma_empresa_suscripcion_path(empresa_id) ],
          [ :get, new_plataforma_empresa_suscripcion_path(empresa_id) ],
          [ :post, plataforma_empresa_suscripcion_path(empresa_id), { suscripcion: { dias_prueba: "14", monto_mensual: "1", ciclo_meses: "1" } } ],
          [ :get, edit_plataforma_empresa_suscripcion_path(empresa_id) ],
          [ :patch, plataforma_empresa_suscripcion_path(empresa_id), { suscripcion: { monto_mensual: "1" } } ],
          [ :patch, suspender_plataforma_empresa_suscripcion_path(empresa_id) ],
          [ :patch, reactivar_plataforma_empresa_suscripcion_path(empresa_id) ],
          [ :post, plataforma_empresa_suscripcion_pagos_path(empresa_id), datos_pago(s.token_pago) ]
        ].map do |verbo, ruta, params|
          send(verbo, ruta, params: params)
          assert_response :forbidden, "#{usuario} #{verbo.upcase} #{ruta}"
          response.body
        end
        @cuerpos_por_id ||= {}
        @cuerpos_por_id[[ usuario, empresa_id ]] = cuerpos
      end
      assert_equal @cuerpos_por_id[[ usuario, @empresa.id ]], @cuerpos_por_id[[ usuario, 999_999_999 ]],
                   "#{usuario}: el 403 no debe delatar si la empresa existe"
      cerrar_sesion
    end

    assert_equal [ 2_500, false, nil ], s.reload.values_at(:monto_mensual_centavos, :suspendida_manual, :pagado_hasta)
    assert_equal [ 1, 0 ], [ Suscripcion.count, PagoSuscripcion.count ]
  end
end
