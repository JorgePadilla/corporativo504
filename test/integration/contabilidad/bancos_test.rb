require "test_helper"

# Pantallas de la fase 4: cuentas bancarias, depósito de caja y conciliación; permisos y aislamiento.
class Contabilidad::BancosIntegracionTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa)
    @contador = crear_contador!(@empresa)
  end

  def en_tenant(&) = con_tenant(@empresa, &)

  test "el contador abre una cuenta, registra un depósito de caja y la concilia" do
    iniciar_sesion(@contador)
    get contabilidad_cuentas_bancarias_path
    assert_response :success

    post contabilidad_cuentas_bancarias_path, params: { cuenta_bancaria: { banco: "Banco Atlántida", numero: "1100-22", nombre: "", recibe_transferencias: "1" } }
    cuenta = en_tenant { CuentaBancaria.last }
    assert_redirected_to contabilidad_cuenta_bancaria_path(cuenta)
    assert en_tenant { cuenta.recibe_transferencias? }

    get new_contabilidad_cuenta_bancaria_movimiento_bancario_path(cuenta, tipo: "deposito_caja")
    assert_response :success
    assert_select "#form-movimiento-bancario select[name='movimiento_bancario[sesion_caja_id]']"

    post contabilidad_cuenta_bancaria_movimientos_bancarios_path(cuenta),
         params: { movimiento_bancario: { tipo: "deposito_caja", fecha: @hoy.iso8601, monto: "2,500.00", descripcion: "Depósito del cierre",
                                          referencia: "BOL-9", tienda_id: tiendas(:centro).id, sesion_caja_id: "" } }
    assert_redirected_to contabilidad_cuenta_bancaria_path(cuenta)
    deposito = en_tenant { MovimientoBancario.last }
    assert en_tenant { deposito.partida.estado_contabilizada? }
    follow_redirect!
    assert_select "#movimientos-banco", text: /Depósito del cierre/
    assert_select "#saldo-banco", text: /L 2,500.00/

    post contabilidad_cuenta_bancaria_conciliaciones_bancarias_path(cuenta),
         params: { conciliacion_bancaria: { fecha_corte: @hoy.iso8601, saldo_estado_cuenta: "2,500.00" }, conciliados: [ deposito.id ] }
    conciliacion = en_tenant { ConciliacionBancaria.last }
    assert_redirected_to contabilidad_cuenta_bancaria_conciliacion_bancaria_path(cuenta, conciliacion)
    post cerrar_contabilidad_cuenta_bancaria_conciliacion_bancaria_path(cuenta, conciliacion)
    assert en_tenant { conciliacion.reload.cerrada? }
  end

  test "un monto mal escrito vuelve al formulario con el error" do
    cuenta = en_tenant { CuentaBancaria.abrir!(banco: "BAC", numero: "1") }
    iniciar_sesion(usuarios(:admin))
    post contabilidad_cuenta_bancaria_movimientos_bancarios_path(cuenta),
         params: { movimiento_bancario: { tipo: "abono", fecha: @hoy.iso8601, monto: "1,5", descripcion: "Mal", cuenta_contrapartida_id: "" } }
    assert_response :unprocessable_content
    assert_select "#errores"
    assert_equal 0, en_tenant { MovimientoBancario.count }
  end

  test "cajero y bodeguero no entran; sin el módulo, nadie; pausada, solo lectura" do
    cuenta = en_tenant { CuentaBancaria.abrir!(banco: "BAC", numero: "1") }
    [ usuarios(:cajero), usuarios(:bodeguero), usuarios(:supervisor) ].each do |usuario|
      iniciar_sesion(usuario)
      get contabilidad_cuentas_bancarias_path
      assert_response :forbidden, usuario.email
    end

    iniciar_sesion(usuarios(:admin))
    @empresa.update!(contabilidad_pausada_at: Time.current)
    get contabilidad_cuenta_bancaria_path(cuenta)
    assert_response :success
    get new_contabilidad_cuenta_bancaria_movimiento_bancario_path(cuenta)
    assert_response :forbidden

    @empresa.update!(contabilidad_desde: nil, contabilidad_pausada_at: nil)
    get contabilidad_cuentas_bancarias_path
    assert_response :forbidden
  end

  test "no se ven las cuentas de otra empresa" do
    ajena = empresas(:secundaria)
    activar_contabilidad!(ajena)
    ajena_cuenta = con_tenant(ajena) { CuentaBancaria.abrir!(banco: "Banco Ajeno", numero: "999") }
    iniciar_sesion(@contador)
    get contabilidad_cuentas_bancarias_path
    assert_respuesta_aislada("Banco Ajeno")
    get contabilidad_cuenta_bancaria_path(ajena_cuenta)
    assert_response :not_found
  end
end
