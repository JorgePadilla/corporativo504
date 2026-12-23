require "test_helper"

# Pantallas de la fase 6: cuentas por cobrar (auxiliar y antigüedad), abonos (también del supervisor), saldos iniciales y
# Libro de Ventas; permisos y aislamiento.
class Contabilidad::CuentasPorCobrarIntegracionTest < ActionDispatch::IntegrationTest
  include ServiciosPruebasHelper

  setup do
    @empresa = empresas(:principal)
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa)
    @contador = crear_contador!(@empresa)
    entrada!(productos(:arroz), 10_000)
    @factura = Ventas::Cobrar.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
                             .cobrar!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 } ], forma: :credito,
                                      cliente_documento: "08019005123499", cliente_nombre: "Constructora del Norte").factura
  end

  def en_tenant(&) = con_tenant(@empresa, &)

  test "el contador ve la cuenta por cobrar de la venta al crédito; el supervisor cobra un abono por caja" do
    iniciar_sesion(@contador)
    get contabilidad_cuentas_por_cobrar_path
    assert_response :success
    assert_select "#antiguedad-cxc", text: /Constructora del Norte/
    get contabilidad_cuentas_por_cobrar_path(format: :xlsx)
    assert_response :success
    cuenta = en_tenant { CuentaPorCobrar.sole }

    iniciar_sesion(usuarios(:supervisor))
    get contabilidad_cuenta_por_cobrar_path(cuenta)
    assert_response :success
    post contabilidad_cuenta_por_cobrar_abonos_cliente_path(cuenta),
         params: { abono_cliente: { monto: "43.00", fecha: @hoy.iso8601, medio: "caja", tienda_id: tiendas(:centro).id,
                                    sesion_caja_id: sesiones_caja(:abierta).id, referencia: "" } }
    assert_redirected_to contabilidad_cuenta_por_cobrar_path(cuenta)
    en_tenant do
      assert_equal 0, cuenta.reload.saldo_centavos
      assert cuenta.abonos.sole.movimiento_caja.tipo_entrada?
    end
  end

  test "el contador registra un saldo inicial y ve el Libro de Ventas" do
    iniciar_sesion(@contador)
    get new_contabilidad_cuenta_por_cobrar_path
    assert_response :success
    post contabilidad_cuentas_por_cobrar_path, params: { cuenta_por_cobrar: { cliente_id: "", cliente_nombre: "Ferretería Vieja", factura_id: "",
                                                                             tienda_id: tiendas(:centro).id, fecha: (@empresa.contabilidad_desde - 3).iso8601,
                                                                             vencimiento: "", monto: "1,000.00", descripcion: "" } }
    cuenta = en_tenant { CuentaPorCobrar.origen_apertura.sole }
    assert_redirected_to contabilidad_cuenta_por_cobrar_path(cuenta)

    get contabilidad_libro_ventas_path(mes: @hoy.strftime("%Y-%m"))
    assert_select "#libro-ventas", text: /#{Regexp.escape(@factura.numero)}/
    get contabilidad_libro_ventas_path(mes: @hoy.strftime("%Y-%m"), format: :xlsx)
    assert_response :success
  end

  test "cajero y bodeguero no entran; el supervisor no registra saldos iniciales; sin el módulo, nadie" do
    [ usuarios(:cajero), usuarios(:bodeguero) ].each do |usuario|
      iniciar_sesion(usuario)
      get contabilidad_cuentas_por_cobrar_path
      assert_response :forbidden
    end
    iniciar_sesion(usuarios(:supervisor))
    get new_contabilidad_cuenta_por_cobrar_path
    assert_response :forbidden
    get contabilidad_libro_ventas_path
    assert_response :forbidden

    @empresa.update!(contabilidad_desde: nil)
    iniciar_sesion(usuarios(:admin))
    get contabilidad_cuentas_por_cobrar_path
    assert_response :forbidden
  end

  test "no se ven las cuentas por cobrar de otra empresa" do
    ajena = empresas(:secundaria)
    activar_contabilidad!(ajena)
    ajena_cuenta = con_tenant(ajena) do
      CuentaPorCobrar.registrar_apertura!(usuario: usuarios(:cajero_segunda), cliente_nombre: "Cliente Ajeno", monto: "10", fecha: ajena.contabilidad_desde - 1)
    end
    iniciar_sesion(@contador)
    get contabilidad_cuentas_por_cobrar_path
    assert_respuesta_aislada("Cliente Ajeno")
    get contabilidad_cuenta_por_cobrar_path(ajena_cuenta)
    assert_response :not_found
  end
end
