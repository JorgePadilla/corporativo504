require "test_helper"

# Panel (docs/bosquejos/Main.dc.html): las cifras de ventas solo con ver_ventas (admin y supervisor);
# cajero y bodeguero ven un panel sin ventas (su caja, productos bajo el mínimo si pueden verlos).
class Reportes::PanelTest < ActionDispatch::IntegrationTest
  setup do
    hoy = Reportes::Periodo.dia
    # Hoy (hora de Honduras): una factura de L 43.00 en efectivo y una nota de crédito de L 21.50.
    @factura = crear_documento!(sesion: sesiones_caja(:abierta), cliente: cliente,
                                lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2000 } ],
                                pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: hoy.begin + 1.hour)
    crear_documento!(sesion: sesiones_caja(:abierta), tipo: :nota_credito, referencia: @factura, cliente: cliente,
                     lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                     pagos: [ { forma: :efectivo, monto_centavos: :total } ], creada_at: hoy.begin + 2.hours)
    # Hace 3 días: L 30.00.
    crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 1000 } ],
                     creada_at: hoy.begin - 3.days + 5.hours)
    # Arroz bajo el mínimo (10) en la bodega centro: 4 unidades.
    con_tenant(empresas(:principal)) do
      Inventario::Kardex.registrar!(bodega: bodegas(:centro), producto: productos(:arroz), tipo: :compra,
                                    cantidad_milesimas: 4000, costo_unit_centavos: 1700, usuario: usuarios(:admin),
                                    referencia: "Compra de prueba")
    end
    # Otra empresa: una venta y un producto bajo mínimo que no deben aparecer.
    crear_documento!(sesion: sesiones_caja(:segunda_abierta), lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1000 } ])
  end

  test "el admin ve los indicadores de ventas, la gráfica de 7 días, las cajas, el CAI por vencer y el bajo mínimo" do
    iniciar_sesion(usuarios(:admin))
    get root_path

    assert_response :success
    assert_select "#kpi-ventas-hoy", /L 21\.50/   # 43.00 − 21.50
    assert_select "#kpi-facturas-hoy", /1/
    assert_select "#kpi-facturas-hoy", /1 nota de crédito/
    assert_select "#kpi-ticket", /L 43\.00/
    assert_select "#grafica-ventas[data-controller='reportes--grafica']"
    serie = JSON.parse(css_select("#grafica-ventas").first["data-reportes--grafica-serie-value"])
    assert_equal 7, serie.size
    assert_equal 2_150, serie.last["centavos"]
    assert_equal 3_000, serie[3]["centavos"]
    assert_select "#total-semana", "L 51.50"
    assert_select "#cajas-panel", /Caja 1.*#{usuarios(:cajero).nombre}.*Abierta/m
    assert_select "#avisos-cai [role=alert]", /CAI de Caja 2/ # caja2_factura vence en 12 días
    assert_select "#tabla-bajo-minimo tbody tr", /Arroz Progreso.*4.*10/m
    assert_respuesta_aislada(productos(:clavos).nombre, tiendas(:segunda).nombre, cajas(:caja_segunda).nombre)
  end

  test "el supervisor ve las cifras de su tienda" do
    iniciar_sesion(usuarios(:supervisor))
    get root_path

    assert_select "#kpi-ventas-hoy", /L 21\.50/
    assert_select "#cajas-panel", /Caja 1/
    assert_select "#cajas-panel", text: /Caja Norte/, count: 0
  end

  test "el cajero ve su turno y ninguna cifra de ventas" do
    iniciar_sesion(usuarios(:cajero))
    get root_path

    assert_response :success
    assert_select "main", text: /ventas/i, count: 0
    assert_select "#kpis-panel, #grafica-ventas, #avisos-cai, #bajo-minimo, #cajas-panel", count: 0
    assert_select "#mi-caja", /Caja 1/
    refute_includes response.body, "L 43.00"
    refute_includes response.body, "L 21.50"
  end

  test "el cajero sin turno abierto ve cómo abrir caja" do
    con_tenant(empresas(:principal)) { sesiones_caja(:abierta).update!(cerrada_at: Time.current) }
    iniciar_sesion(usuarios(:cajero))
    get root_path

    assert_select "#mi-caja", /No tiene un turno abierto/
    assert_select "#mi-caja a[href=?]", caja_root_path
  end

  test "el bodeguero ve los productos bajo el mínimo y ninguna cifra de ventas" do
    iniciar_sesion(usuarios(:bodeguero))
    get root_path

    assert_response :success
    assert_select "main", text: /ventas/i, count: 0
    assert_select "#kpis-panel, #grafica-ventas, #mi-caja, #cajas-panel", count: 0
    assert_select "#tabla-bajo-minimo tbody tr", /Arroz Progreso/
    assert_select "#tabla-bajo-minimo", text: /Frijol/, count: 0 # sin existencia registrada
    assert_respuesta_aislada(productos(:clavos).nombre)
  end

  private
    def cliente
      @cliente ||= con_tenant(empresas(:principal)) { Cliente.create!(nombre: "Pulpería El Sol", rtn: "08019005654321") }
    end
end
