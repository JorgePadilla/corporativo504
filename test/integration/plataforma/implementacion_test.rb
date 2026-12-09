require "test_helper"

# Consola plataforma, pestaña "Implementación" (frente plataforma-implementacion): monto pactado en lempiras, notas,
# abonos y saldo pendiente.
class PlataformaImplementacionIntegracionTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @suscripcion = Suscripcion.create!(empresa: @empresa, prueba_hasta: Date.current + 14, implementacion_centavos: 800_000,
                                       implementacion_notas: "Instalación y capacitación")
    iniciar_sesion(usuarios(:plataforma))
  end

  # El valor que la pantalla trae en un campo del formulario del abono.
  def valor_del_formulario(campo)
    css_select("#form-abono [name='abono[#{campo}]']").first["value"]
  end

  def enviar_abono(monto, visto:, metodo: "transferencia", referencia: nil, nota: "", pagado_el: Date.current)
    post plataforma_empresa_implementacion_abonos_path(@empresa),
         params: { abono: { monto: monto, metodo: metodo, referencia: referencia, nota: nota, pagado_el: pagado_el.iso8601,
                            ultimo_abono_visto: visto } }
  end

  test "pago único de un clic: el monto viene lleno con el saldo y la implementación queda pagada" do
    get plataforma_empresa_implementacion_path(@empresa)
    assert_response :success
    assert_select "#pestanas-empresa a[aria-current=page]", "Implementación"
    assert_select "#kpi-pactado", /L 8,000.00/
    assert_select "#kpi-pagado", /L 0.00/
    assert_select "#kpi-saldo", /L 8,000.00/
    assert_select "#estado-implementacion", /Pendiente/
    assert_select "#notas-implementacion", /Instalación y capacitación/
    assert_select "#abonos-implementacion", /Todavía no hay abonos/
    assert_equal Date.current.iso8601, valor_del_formulario(:pagado_el)

    enviar_abono(valor_del_formulario(:monto), visto: valor_del_formulario(:ultimo_abono_visto), referencia: "BAC 1234",
                                                  nota: "Pago completo al firmar")
    assert_redirected_to plataforma_empresa_implementacion_path(@empresa)
    assert_equal "Abono de L 8,000.00 registrado. La implementación quedó pagada.", flash[:notice]

    follow_redirect!
    assert_select "#estado-implementacion", /Pagada/
    assert_select "#kpi-saldo", /L 0.00/
    assert_select "#abonos-implementacion", /BAC 1234/
    assert_select "#abonos-implementacion", /Pago completo al firmar/
    assert_select "#abonos-implementacion", /Transferencia/
    assert_select "#abonos-implementacion", /#{usuarios(:plataforma).nombre}/
    assert_select "#form-abono", 0
    assert_select "#abono-pagada"
    assert_equal [ 800_000, 0 ], [ @suscripcion.implementacion_pagada_centavos, @suscripcion.saldo_implementacion_centavos ]
  end

  test "dos abonos: el saldo cuadra y el formulario se llena con lo que falta" do
    get plataforma_empresa_implementacion_path(@empresa)
    enviar_abono("3,500.50", visto: valor_del_formulario(:ultimo_abono_visto), metodo: "deposito")
    assert_equal "Abono de L 3,500.50 registrado. Saldo pendiente: L 4,499.50.", flash[:notice]

    follow_redirect!
    assert_equal "4,499.50", valor_del_formulario(:monto)
    assert_select "#estado-implementacion", /Pendiente/
    enviar_abono(valor_del_formulario(:monto), visto: valor_del_formulario(:ultimo_abono_visto), metodo: "efectivo")

    follow_redirect!
    assert_select "#estado-implementacion", /Pagada/
    assert_select "#kpi-pagado", /L 8,000.00/
    assert_select "#kpi-pagado", /2 abonos/
    assert_equal 2, @suscripcion.pagos_implementacion.count
  end

  test "un abono mayor que el saldo se rechaza con el motivo y no queda nada" do
    get plataforma_empresa_implementacion_path(@empresa)
    assert_no_difference -> { PagoImplementacion.count } do
      enviar_abono("8,000.01", visto: valor_del_formulario(:ultimo_abono_visto))
    end
    assert_response :unprocessable_content
    assert_select "#errores", /El abono de L 8,000.01 pasa del saldo pendiente de L 8,000.00/
    assert_equal "8,000.01", valor_del_formulario(:monto), "conserva lo escrito"

    enviar_abono("1,5", visto: 0)
    assert_response :unprocessable_content
    assert_select "#errores", /la coma solo separa miles/
    enviar_abono("", visto: 0)
    assert_select "#errores", /Escriba el monto del abono/
    assert_equal 0, PagoImplementacion.count
  end

  test "el doble envío del formulario no duplica el abono" do
    get plataforma_empresa_implementacion_path(@empresa)
    visto = valor_del_formulario(:ultimo_abono_visto)

    enviar_abono("2,000.00", visto: visto, referencia: "Dep 77")
    enviar_abono("2,000.00", visto: visto, referencia: "Dep 77")
    assert_redirected_to plataforma_empresa_implementacion_path(@empresa)
    assert_match "ya estaba registrado", flash[:notice]
    assert_equal [ 1, 600_000 ], [ @suscripcion.pagos_implementacion.count, @suscripcion.saldo_implementacion_centavos ]

    get plataforma_empresa_implementacion_path(@empresa)
    enviar_abono("2,000.00", visto: valor_del_formulario(:ultimo_abono_visto), referencia: "Dep 77")
    assert_equal 2, @suscripcion.pagos_implementacion.count, "otro abono igual desde una carga nueva sí se registra"
  end

  test "editar el pactado y las notas; no puede quedar por debajo de lo abonado" do
    @suscripcion.registrar_abono!(monto_centavos: 500_000, metodo: "efectivo", pagado_el: Date.current, usuario: usuarios(:plataforma))

    get edit_plataforma_empresa_implementacion_path(@empresa)
    assert_response :success
    assert_select "#form-implementacion input[name='implementacion[pactado]'][value='8,000.00']"

    patch plataforma_empresa_implementacion_path(@empresa), params: { implementacion: { pactado: "4,999.99", implementacion_notas: "Rebaja" } }
    assert_response :unprocessable_content
    assert_select "#errores", /no puede ser menor que lo ya abonado \(L 5,000.00\)/
    assert_select "#form-implementacion textarea", /Rebaja/
    assert_equal 800_000, @suscripcion.reload.implementacion_centavos

    patch plataforma_empresa_implementacion_path(@empresa), params: { implementacion: { pactado: "", implementacion_notas: "" } }
    assert_response :unprocessable_content
    assert_select "#errores", /Escriba el monto pactado/
    patch plataforma_empresa_implementacion_path(@empresa), params: { implementacion: { pactado: "7.5.0", implementacion_notas: "" } }
    assert_response :unprocessable_content
    assert_equal 800_000, @suscripcion.reload.implementacion_centavos

    patch plataforma_empresa_implementacion_path(@empresa), params: { implementacion: { pactado: "L 7,500", implementacion_notas: " Rebaja por pago al contado " } }
    assert_redirected_to plataforma_empresa_implementacion_path(@empresa)
    assert_equal [ 750_000, "Rebaja por pago al contado" ], @suscripcion.reload.values_at(:implementacion_centavos, :implementacion_notas)
  end

  test "sin pactar: no se ofrece el formulario del abono" do
    @suscripcion.update!(implementacion_centavos: 0)
    get plataforma_empresa_implementacion_path(@empresa)
    assert_select "#estado-implementacion", /Sin pactar/
    assert_select "#form-abono", 0
    assert_select "#abono-sin-pactar a[href=?]", edit_plataforma_empresa_implementacion_path(@empresa)
  end

  test "empresa sin suscripción: estado vacío que lleva a crearla, y nada se puede registrar" do
    otra = empresas(:secundaria)
    get plataforma_empresa_implementacion_path(otra)
    assert_response :success
    assert_select "#implementacion-sin-suscripcion", /todavía no tiene suscripción/
    assert_select "#implementacion-sin-suscripcion a[href=?]", new_plataforma_empresa_suscripcion_path(otra)
    assert_select "#form-abono", 0

    get edit_plataforma_empresa_implementacion_path(otra)
    assert_redirected_to plataforma_empresa_implementacion_path(otra)
    patch plataforma_empresa_implementacion_path(otra), params: { implementacion: { pactado: "8,000" } }
    assert_redirected_to plataforma_empresa_implementacion_path(otra)
    assert_no_difference -> { PagoImplementacion.count } do
      post plataforma_empresa_implementacion_abonos_path(otra), params: { abono: { monto: "100", metodo: "efectivo", pagado_el: Date.current.iso8601 } }
    end
    assert_redirected_to plataforma_empresa_implementacion_path(otra)
    assert_match "no tiene suscripción", flash[:alert]
    assert_nil otra.reload.suscripcion
  end

  test "cada empresa ve solo sus abonos" do
    @suscripcion.registrar_abono!(monto_centavos: 100_000, metodo: "efectivo", referencia: "SOLO-PRINCIPAL", pagado_el: Date.current,
                                  usuario: usuarios(:plataforma))
    otra = Suscripcion.create!(empresa: empresas(:secundaria), prueba_hasta: Date.current + 14, implementacion_centavos: 700_000)

    get plataforma_empresa_implementacion_path(empresas(:secundaria))
    assert_select "#abonos-implementacion", text: /SOLO-PRINCIPAL/, count: 0
    assert_select "#kpi-saldo", /L 7,000.00/
    assert_equal 0, otra.pagos_implementacion.count
  end
end
