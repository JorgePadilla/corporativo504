require "test_helper"

# Panel con varias tiendas (filtro ?tienda_id=): pestañas Todas / cada tienda para quien ve ventas, tabla "Ventas por
# tienda" con el neto de hoy y de los últimos 7 días, y cifras de una sola tienda al escogerla. Los avisos (CAI por
# vencer) siguen cubriendo todas las tiendas. Una tienda ajena (otra empresa o fuera de la membresía) se ignora.
class Reportes::PanelTiendasTest < ActionDispatch::IntegrationTest
  setup do
    hoy = Reportes::Periodo.dia
    # Centro hoy: L 43.00 − nota de crédito L 21.50 = L 21.50; hace 3 días: L 30.00.
    factura = crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2000 } ],
                               pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: hoy.begin + 1.hour)
    crear_documento!(sesion: sesiones_caja(:abierta), tipo: :nota_credito, referencia: factura,
                     lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: hoy.begin + 2.hours)
    crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 1000 } ],
                     creada_at: hoy.begin - 3.days + 5.hours)
    # Norte hoy: L 300.00.
    norte = con_tenant(empresas(:principal)) do
      SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 0)
    end
    crear_documento!(sesion: norte, lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 10_000 } ],
                     creada_at: hoy.begin + 3.hours)
    # Otra empresa: L 1,234.56 hoy, no debe aparecer.
    crear_documento!(sesion: sesiones_caja(:segunda_abierta),
                     lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1000, precio_unit_centavos: 123_456 } ],
                     creada_at: hoy.begin + 4.hours)
  end

  test "el admin ve las pestañas, el consolidado y la comparación por tienda" do
    iniciar_sesion(usuarios(:admin))
    get root_path

    assert_response :success
    assert_select "#filtro-tienda-panel [role=tab]", 3
    assert_select "#filtro-tienda-panel [role=tab][aria-selected=true]", "Todas"
    assert_select "#kpi-ventas-hoy", /L 321\.50/
    assert_select "#tabla-por-tienda tbody tr", 2
    assert_select "#tabla-por-tienda tbody tr:nth-child(1)", /Tienda Centro.*L 21\.50.*L 51\.50/m
    assert_select "#tabla-por-tienda tbody tr:nth-child(2)", /Tienda Norte.*L 300\.00.*L 300\.00/m
    assert_select "#total-semana", "L 351.50"
    assert_respuesta_aislada(tiendas(:segunda).nombre, "1,234.56")
  end

  test "con una tienda escogida las cifras y las cajas son solo de ella, pero los avisos de CAI cubren todas" do
    iniciar_sesion(usuarios(:admin))
    get root_path(tienda_id: tiendas(:norte).id)

    assert_response :success
    assert_select "#filtro-tienda-panel [role=tab][aria-selected=true]", /Tienda Norte/
    assert_select "#kpi-ventas-hoy", /L 300\.00/
    assert_select "#total-semana", "L 300.00"
    assert_select "#ventas-por-tienda", count: 0
    assert_select "#cajas-panel", /Caja Norte/
    assert_select "#cajas-panel", text: /Caja 1/, count: 0
    assert_select "#avisos-cai [role=alert]", /CAI de Caja 2/ # caja de la Tienda Centro
    assert_select "a[href=?]", reportes_root_path(tienda_id: tiendas(:norte).id)
  end

  test "una tienda de otra empresa o un parámetro malformado dejan el panel en Todas" do
    iniciar_sesion(usuarios(:admin))

    get root_path(tienda_id: tiendas(:segunda).id)
    assert_response :success
    assert_select "#kpi-ventas-hoy", /L 321\.50/
    assert_select "#filtro-tienda-panel [role=tab][aria-selected=true]", "Todas"
    assert_respuesta_aislada(tiendas(:segunda).nombre, "1,234.56")

    get root_path, params: { tienda_id: [ "x" ] }
    assert_response :success
    assert_select "#kpi-ventas-hoy", /L 321\.50/
  end

  test "el supervisor de una tienda no tiene pestañas ni puede ver otra tienda con el parámetro" do
    iniciar_sesion(usuarios(:supervisor))
    get root_path(tienda_id: tiendas(:norte).id)

    assert_response :success
    assert_select "#filtro-tienda-panel", count: 0
    assert_select "#ventas-por-tienda", count: 0
    assert_select "#kpi-ventas-hoy", /L 21\.50/
    assert_select "body", text: /Caja Norte/, count: 0
  end

  test "el cajero no ve el filtro de tiendas" do
    iniciar_sesion(usuarios(:cajero))
    get root_path

    assert_response :success
    assert_select "#filtro-tienda-panel", count: 0
    assert_select "#ventas-por-tienda", count: 0
  end
end
