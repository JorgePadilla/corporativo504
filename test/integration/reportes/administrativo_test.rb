require "test_helper"

# Pantalla del reporte administrativo (Reportes::AdministrativosController): solo admin y contador (ver_utilidad), con el
# módulo reportes; HTML, Excel y PDF; filtro por categoría; otra empresa no aparece.
class Reportes::AdministrativoIntegracionTest < ActionDispatch::IntegrationTest
  include ServiciosPruebasHelper

  setup do
    @empresa = empresas(:principal)
    entrada!(productos(:arroz), 10_000)
    entrada!(productos(:frijol), 10_000)
    Ventas::Cobrar.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero)).cobrar!(
      lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 0 },
                { producto: productos(:frijol), cantidad_milesimas: 1_000, descuento_centavos: 0 } ], forma: :efectivo
    )
    Ventas::Cobrar.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                  .cobrar!(lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000, descuento_centavos: 0 } ], forma: :efectivo)
  end

  def rutas = [ reportes_administrativo_path, reportes_administrativo_path(format: :xlsx), reportes_administrativo_path(format: :pdf) ]

  test "el admin ve ventas sin ISV, utilidad y margen; la pestaña aparece en Reportes" do
    iniciar_sesion(usuarios(:admin))
    get reportes_administrativo_path(periodo: "mes")

    assert_response :success
    assert_select "h1", "Reporte administrativo"
    assert_select "#kpi-ventas", /L 65\.39/        # 2 × 18.70 (redondeo de invoicehn: 37.39) + 28.00
    assert_select "#kpi-utilidad-bruta", /L 11\.39/ # − costo 2 × 17.00 − 20.00
    assert_select "#kpi-utilidad-bruta", /Margen 17\.4 %/
    assert_select "#administrativo-por-producto tr", /Arroz Progreso.*L 37\.39/m
    assert_select "#administrativo-por-vendedor tr", /#{usuarios(:cajero).nombre}/
    assert_select "#filtro-categoria select option", "Granos"
    assert_no_match productos(:clavos).nombre, response.body

    get reportes_cierre_path
    assert_select "#pestanas-reportes a[href^=?]", reportes_administrativo_path
  end

  test "filtro por categoría: solo esa categoría; una categoría que no existe se ignora" do
    con_tenant(@empresa) { productos(:frijol).update!(categoria: "Legumbres") }
    iniciar_sesion(usuarios(:admin))

    get reportes_administrativo_path(periodo: "mes", categoria: "Legumbres")
    assert_select "#kpi-ventas", /L 28\.00/
    assert_select "#administrativo-por-producto tr", text: /Arroz/, count: 0

    get reportes_administrativo_path(periodo: "mes", categoria: "No existe")
    assert_select "#kpi-ventas", /L 65\.39/
  end

  test "Excel y PDF" do
    iniciar_sesion(usuarios(:admin))
    get reportes_administrativo_path(periodo: "mes", format: :xlsx)
    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
    assert_match(/reporte-administrativo-mes-/, response.headers["Content-Disposition"])

    get reportes_administrativo_path(periodo: "mes", format: :pdf)
    assert_response :success
    assert response.body.start_with?("%PDF")
  end

  test "el contador lo ve; supervisor, cajero y bodeguero no (ni la pestaña)" do
    activar_contabilidad!(@empresa)
    iniciar_sesion(crear_contador!(@empresa))
    rutas.each { |ruta| get ruta; assert_response :success, "el contador no entró a #{ruta}" }

    %i[supervisor cajero bodeguero].each do |rol|
      iniciar_sesion(usuarios(rol))
      rutas.each { |ruta| get ruta; assert_response :forbidden, "#{rol} entró a #{ruta}" }
    end

    iniciar_sesion(usuarios(:supervisor))
    get reportes_cierre_path
    assert_select "#pestanas-reportes a[href^=?]", reportes_administrativo_path, count: 0
  end

  test "sin el módulo reportes en ninguna tienda: acceso denegado" do
    sin_tenant { @empresa.tiendas.each { |t| t.update!(modulos: {}) } }
    iniciar_sesion(usuarios(:admin))
    get reportes_administrativo_path
    assert_response :forbidden
  end
end
