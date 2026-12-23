require "test_helper"

# Pantallas de la fase 3: Estado de Resultados, Balance General y Libro de Inventarios y Balances en HTML, Excel y PDF,
# con sus permisos (admin y contador; 403 a los demás y sin el módulo) y el aislamiento entre empresas.
class Contabilidad::EstadosFinancierosIntegracionTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @hoy = Reportes::Periodo.hoy
    activar_contabilidad!(@empresa)
    @contador = crear_contador!(@empresa)
    contabilizar!(@empresa, [ [ "110101", 1_000_000, 0 ], [ "310101", 0, 1_000_000 ] ], concepto: "Capital", tienda: tiendas(:centro))
    contabilizar!(@empresa, [ [ "110101", 500_000, 0 ], [ "410103", 0, 500_000 ] ], concepto: "Ventas", tienda: tiendas(:centro))
    contabilizar!(@empresa, [ [ "610103", 100_000, 0 ], [ "110101", 0, 100_000 ] ], concepto: "Alquiler", tienda: tiendas(:centro))
  end

  RUTAS = %i[contabilidad_resultados_path contabilidad_balance_path contabilidad_inventarios_balances_path].freeze

  test "el contador ve los tres estados en HTML, Excel y PDF" do
    iniciar_sesion(@contador)

    get contabilidad_resultados_path
    assert_response :success
    assert_select "#utilidad-del-periodo", text: /Utilidad neta del período: L 4,000.00/
    assert_select "#estado-resultados #utilidad-neta", text: /L 4,000.00/
    assert_select "#estado-resultados", text: /Ventas exentas/
    get contabilidad_resultados_path(tienda_id: tiendas(:norte).id)
    assert_select "#utilidad-del-periodo", text: /L 0.00/

    get contabilidad_balance_path
    assert_select "#cuadre-balance", text: /Cuadra/
    assert_select "#balance-general #total-activo", text: /L 14,000.00/
    assert_select "#balance-general #resultado-en-curso", text: /L 4,000.00/
    get contabilidad_balance_path(nivel: 2)
    assert_select "#balance-general", text: /Activo corriente/
    assert_select "#balance-general", { text: /Caja general/, count: 0 }, "con nivel 2 no baja a las cuentas de movimiento"

    get contabilidad_inventarios_balances_path
    assert_response :success
    assert_select "#total-inventario"
    assert_select "#balance-general"
    assert_select "#estado-resultados #utilidad-neta", text: /L 4,000.00/

    RUTAS.each do |ruta|
      get send(ruta, format: :xlsx)
      assert_response :success, ruta
      assert_equal "PK", response.body[0, 2], ruta
      get send(ruta, format: :pdf)
      assert_response :success, ruta
      assert_equal "%PDF", response.body[0, 4], ruta
    end
  end

  test "el admin los ve; el supervisor y el cajero no; sin el módulo, nadie" do
    iniciar_sesion(usuarios(:admin))
    RUTAS.each { |ruta| get send(ruta); assert_response :success, ruta }
    get contabilidad_root_path
    assert_select "#menu-contabilidad", text: /Estado de resultados.*Balance general.*Inventarios y balances/m

    %i[supervisor cajero].each do |rol|
      iniciar_sesion(usuarios(rol))
      RUTAS.each { |ruta| get send(ruta); assert_response :forbidden, "#{rol} #{ruta}" }
    end

    @empresa.update!(contabilidad_desde: nil)
    iniciar_sesion(usuarios(:admin))
    RUTAS.each { |ruta| get send(ruta); assert_response :forbidden, "sin módulo #{ruta}" }
  end

  test "aislamiento: los estados no muestran montos de otra empresa" do
    otra = empresas(:secundaria)
    activar_contabilidad!(otra)
    contabilizar!(otra, [ [ "110101", 777_777_777, 0 ], [ "410103", 0, 777_777_777 ] ], concepto: "Ventas ajenas")
    iniciar_sesion(usuarios(:admin))
    RUTAS.each do |ruta|
      get send(ruta)
      assert_respuesta_aislada("7,777,777.77")
    end
  end
end
