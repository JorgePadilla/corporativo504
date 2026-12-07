require "test_helper"

# Pantallas de compras: formulario de varias líneas, listado con filtros, detalle y la foto autorizada.
class ComprasPantallasTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper
  include ComprasPruebasHelper

  setup do
    @centro = bodegas(:centro)
    @norte = bodegas(:norte)
    @arroz = productos(:arroz)
    @cerveza = productos(:cerveza)
    @frijol = productos(:frijol)
  end

  test "el bodeguero registra una factura de tres líneas con foto: listado, detalle y foto" do
    iniciar_sesion(usuarios(:bodeguero))
    get new_inventario_compra_path
    assert_response :success
    assert_select "#form-compra[data-controller~='inventario--lineas'][data-controller~='inventario--escaner']"
    assert_select "#lineas-compra .fila-compra", 3
    assert_select "template[data-inventario--lineas-target=plantilla] select[name='inventario_compra[lineas][NUEVA][producto_id]']"

    post inventario_compras_path, params: parametros_compra(
      bodega: @centro, proveedor: "Dental Depot Honduras", referencia: "000-001-01-00001234", nota: "Entrega del lunes",
      foto: archivo_compra("factura.png", "image/png"),
      lineas: [ [ @arroz, "10", "18.00" ], [ "", "", "" ], [ @cerveza, "2", "22.50" ], [ @frijol, "3.5", "20.10" ] ]
    )
    compra = sin_tenant { Compra.order(:id).last }
    assert_redirected_to inventario_compra_path(compra)
    assert_equal "Compra registrada: 3 líneas por L 295.35 en Bodega Centro.", flash[:notice]
    assert_equal 18_000 + 4_500 + 7_035, compra.total_centavos

    follow_redirect!
    assert_select "h1", "Compra a Dental Depot Honduras"
    assert_select "#encabezado-compra", text: /000-001-01-00001234/
    assert_select "#encabezado-compra", text: /Entrega del lunes/
    assert_select "#lineas-compra tbody tr", 3
    assert_select "#lineas-compra tbody", text: /Frijol rojo \(libra\).*3\.5 LB.*L 20\.10.*L 70\.35/m
    assert_select "#total-compra", text: /L 295\.35/
    assert_select "img#imagen-factura[src=?]", foto_inventario_compra_path(compra)

    get foto_inventario_compra_path(compra)
    assert_response :success
    assert_equal "image/png", response.media_type
    assert_match(/\Ainline/, response.headers["Content-Disposition"])
    assert_equal File.binread(Rails.root.join("test/fixtures/files/compras/factura.png")), response.body
    assert_equal "nosniff", response.headers["X-Content-Type-Options"]

    get inventario_compras_path
    assert_response :success
    assert_select "#compras tbody tr", 1
    assert_select "#compras", text: /Dental Depot Honduras/
    assert_select "#compras", text: /000-001-01-00001234/
    assert_select "#compras", text: /Bodega Centro/
    assert_select "#compras", text: /L 295\.35/
    assert_select "#compras", text: /Bodeguero|#{usuarios(:bodeguero).nombre}/
    assert_select "#compras [data-foto]", 1
    assert_select "#compras tbody tr td:nth-child(5)", "3"
    assert_select "#compras td", text: /#{I18n.l(compra.created_at.in_time_zone("America/Tegucigalpa"), format: "%d/%m/%Y %H:%M")}/

    # El kardex del producto enlaza el movimiento con su compra
    get inventario_producto_kardex_path(@arroz)
    assert_select "#kardex a[href=?]", inventario_compra_path(compra), text: "000-001-01-00001234"
  end

  test "con errores se vuelve a mostrar el formulario con las filas y el error junto a su fila" do
    iniciar_sesion(usuarios(:bodeguero))
    assert_no_difference -> { sin_tenant { [ Compra.count, MovimientoInventario.count ].sum } } do
      post inventario_compras_path, params: parametros_compra(
        bodega: @centro, proveedor: "Dental Depot", foto: archivo_compra("factura.png", "image/png"),
        lineas: [ [ @arroz, "10", "18.00" ], [ "", "", "" ], [ @cerveza, "1.5", "22" ], [ @frijol, "2", "veinte" ] ]
      )
    end
    assert_response :unprocessable_entity
    assert_select "#errores li", text: "Línea 2: Cantidad debe ser un número entero: Cerveza Salva Vida 355 ml se compra por unidad (UND)"
    assert_select "#errores li", text: /Línea 3: Costo unitario no es un monto válido/
    # Se conservan las tres filas escritas (la vacía no), con lo que se escribió
    assert_select "#lineas-compra .fila-compra", 3
    assert_select "#linea-1 select option[selected][value=?]", @arroz.id.to_s
    assert_select "#linea-1 [role=alert]", count: 0
    assert_select "#linea-2[aria-invalid=true] input[name='inventario_compra[lineas][1][cantidad]'][value='1.5']"
    assert_select "#linea-2 [role=alert]", text: /Cantidad debe ser un número entero/
    assert_select "#linea-3 input.border-error[value='veinte']"
    assert_select "#linea-3 [role=alert]", text: /Costo unitario no es un monto válido/
    assert_select "#inventario_compra_proveedor[value='Dental Depot']"
    assert_select "#ayuda-foto", text: /Vuelva a escoger la foto/
  end

  test "sin líneas, foto falsa o bodega inactiva: 422 y nada guardado" do
    iniciar_sesion(usuarios(:bodeguero))
    post inventario_compras_path, params: parametros_compra(bodega: @centro, lineas: [ [ "", "", "" ] ])
    assert_response :unprocessable_entity
    assert_select "#errores li", text: "Agregue al menos una línea con producto, cantidad y costo"
    assert_select "#lineas-compra .fila-compra", 1

    post inventario_compras_path, params: parametros_compra(bodega: @centro, lineas: [ [ @arroz, "1", "18" ] ],
                                                            foto: archivo_compra("falsa.jpg", "image/jpeg"))
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Foto de la factura debe ser una imagen JPG, PNG o WEBP, o un PDF/

    @norte.update!(activa: false)
    post inventario_compras_path, params: parametros_compra(bodega: @norte, lineas: [ [ @arroz, "1", "18" ] ])
    assert_response :unprocessable_entity
    get new_inventario_compra_path
    assert_select "#inventario_compra_bodega_id option", text: /Bodega Norte/, count: 0
    assert_equal 0, sin_tenant { Compra.count }
  end

  test "el selector de productos no ofrece servicios ni inactivos" do
    con_tenant(empresas(:principal)) do
      Producto.create!(codigo: "SRV-1", nombre: "Limpieza dental", unidad: "UND", precio_centavos: 50_000, tipo_isv: "exento", servicio: true)
      @cerveza.update!(activo: false)
    end
    iniciar_sesion(usuarios(:bodeguero))
    get new_inventario_compra_path(producto_id: @arroz.id, bodega_id: @centro.id)
    assert_select "#inventario_compra_lineas_0_producto_id option[selected][value=?]", @arroz.id.to_s
    assert_select "#inventario_compra_bodega_id option[selected][value=?]", @centro.id.to_s
    assert_select "#lineas-compra option", text: /Limpieza dental/, count: 0
    assert_select "#lineas-compra option", text: /Cerveza/, count: 0
    assert_select "#lineas-compra option", text: /Frijol/
  end

  test "formularios mal formados: 400 o 422, nunca 500" do
    iniciar_sesion(usuarios(:bodeguero))
    [ { inventario_compra: "x" }, { inventario_compra: [ "x" ] } ].each do |parametros|
      post inventario_compras_path, params: parametros
      assert_response :bad_request
    end
    [ { lineas: "x" }, { lineas: [ "x" ] }, { lineas: { "0" => "x" } }, { lineas: { "0" => { producto_id: [ "1" ], cantidad: { a: 1 } } } },
      { bodega_id: [ "1" ], lineas: { "0" => { producto_id: @arroz.id, cantidad: "1", costo: "1" } } } ].each do |datos|
      post inventario_compras_path, params: { inventario_compra: { proveedor: "X", bodega_id: @centro.id }.merge(datos) }
      assert_response :unprocessable_entity, datos.inspect
    end
    assert_equal 0, sin_tenant { Compra.count }
  end

  test "doble envío del mismo formulario: una sola compra" do
    iniciar_sesion(usuarios(:bodeguero))
    parametros = parametros_compra(bodega: @centro, lineas: [ [ @arroz, "5", "18" ] ], proveedor: "Dental Depot")
    post inventario_compras_path, params: parametros
    primera = sin_tenant { Compra.order(:id).last }
    assert_redirected_to inventario_compra_path(primera)

    post inventario_compras_path, params: parametros
    assert_redirected_to inventario_compra_path(primera)
    assert_equal "Esta compra ya estaba registrada (doble envío): no se registró otra vez.", flash[:notice]
    assert_equal 1, sin_tenant { Compra.count }
    assert_equal 5_000, existencia(@centro, @arroz)
  end

  test "listado: estado vacío, filtro por mes, por rango y por proveedor, y página de más" do
    iniciar_sesion(usuarios(:bodeguero))
    get inventario_compras_path
    assert_select "[data-ilustracion]"
    assert_select "h2, h3, p", text: "Aún no hay compras"

    travel_to Time.zone.local(2026, 11, 30, 22, 30) do # 30/11 a las 22:30 en Honduras (ya es 1/12 en UTC)
      crear_compra(@centro, "Dental Depot", "NOV-1")
    end
    travel_to Time.zone.local(2026, 12, 5, 9, 0) do
      crear_compra(@norte, "Insumos Médicos S.A.", "DIC-1")
    end

    get inventario_compras_path(mes: "2026-11")
    assert_select "#compras tbody tr", 1
    assert_select "#compras", text: /NOV-1/
    assert_select "#compras", text: /30\/11\/2026 22:30/

    get inventario_compras_path(desde: "2026-12-01", hasta: "2026-12-31")
    assert_select "#compras tbody tr", 1
    assert_select "#compras", text: /DIC-1/

    get inventario_compras_path(proveedor: "insumos")
    assert_select "#compras tbody tr", 1
    assert_select "#compras", text: /Insumos Médicos/

    get inventario_compras_path(proveedor: "%")
    assert_select "#compras", count: 0
    assert_select "p, h2, h3", text: "No hay compras con estos filtros"

    [ { mes: "2026-13" }, { mes: "x" }, { desde: "2026-02-31" }, { desde: [ "a" ] }, { hasta: "99999-01-01" },
      { proveedor: [ "a" ] }, { pagina: "99999999999999999999" } ].each do |filtros|
      get inventario_compras_path(filtros)
      assert_response :success, filtros.inspect
      assert_select "#compras tbody tr", 2
    end
  end

  test "aislamiento: el listado, el detalle y la foto de otra empresa no aparecen (404)" do
    ajena = con_tenant(empresas(:secundaria)) do
      compra = Inventario::Compra.new(bodegas: Bodega.all, usuario: usuarios(:cajero_segunda), bodega_id: bodegas(:segunda).id,
                                      proveedor: "Ferremax de la Segunda", referencia: "FMX-999",
                                      foto: archivo_compra("factura.png", "image/png"),
                                      lineas: [ { producto_id: productos(:clavos).id, cantidad: "1", costo: "25" } ])
      assert compra.guardar, compra.errors.full_messages.to_sentence
      compra.registro
    end
    propia = crear_compra(@centro, "Dental Depot", "F-1")

    iniciar_sesion(usuarios(:admin))
    get inventario_compras_path
    assert_select "#compras tbody tr", 1
    assert_respuesta_aislada("Ferremax de la Segunda", "FMX-999", bodegas(:segunda).nombre)

    get inventario_compras_path(proveedor: "Ferremax")
    assert_respuesta_aislada("Ferremax de la Segunda", "FMX-999")

    get inventario_compra_path(ajena)
    assert_response :not_found
    get foto_inventario_compra_path(ajena)
    assert_response :not_found

    get inventario_compra_path(propia)
    assert_response :success
    get foto_inventario_compra_path(propia) # sin foto adjunta
    assert_response :not_found
    get inventario_compra_path(id: "abc")
    assert_response :not_found
    get foto_inventario_compra_path(propia, format: :json)
    assert_response :not_acceptable

    # Con la bodega de otra empresa en el formulario: no se registra
    post inventario_compras_path, params: parametros_compra(bodega: bodegas(:segunda), lineas: [ [ @arroz, "1", "18" ] ])
    assert_response :unprocessable_entity
  end

  test "un bodeguero limitado a una tienda no abre las compras de otra tienda" do
    del_norte = crear_compra(@norte, "Solo Norte", "N-1")
    del_centro = crear_compra(@centro, "Solo Centro", "C-1")
    membresias(:bodeguero).update!(tienda: tiendas(:centro))

    iniciar_sesion(usuarios(:bodeguero))
    get inventario_compras_path
    assert_select "#compras", text: /Solo Centro/
    assert_respuesta_aislada("Solo Norte")
    get inventario_compra_path(del_norte)
    assert_response :not_found
    get foto_inventario_compra_path(del_norte)
    assert_response :not_found
    get inventario_compra_path(del_centro)
    assert_response :success
  end

  test "cajero y supervisor: 403 en todas las pantallas de compras; el menú no las ofrece" do
    compra = crear_compra(@centro, "Dental Depot", "F-1")
    %i[cajero supervisor].each do |rol|
      iniciar_sesion(usuarios(rol))
      [ inventario_compras_path, new_inventario_compra_path, inventario_compra_path(compra), foto_inventario_compra_path(compra) ].each do |ruta|
        get ruta
        assert_response :forbidden, "#{rol} #{ruta}"
      end
      post inventario_compras_path, params: parametros_compra(bodega: @centro, lineas: [ [ @arroz, "1", "18" ] ])
      assert_response :forbidden
      get inventario_root_path
      assert_select "#menu-inventario a", text: "Compras", count: 0
      cerrar_sesion
    end
  end

  test "el menú lleva al listado de compras" do
    iniciar_sesion(usuarios(:bodeguero))
    get inventario_root_path
    assert_select "#menu-inventario a[href=?]", inventario_compras_path, text: "Compras"
  end

  test "un plan sin el módulo inventario no abre compras" do
    membresias(:cajero_segunda).update!(rol: "bodeguero")
    iniciar_sesion(usuarios(:cajero_segunda))
    [ inventario_compras_path, new_inventario_compra_path ].each do |ruta|
      get ruta
      assert_response :forbidden
    end
  end

  test "una foto PDF se ofrece con un enlace y se sirve con su tipo" do
    iniciar_sesion(usuarios(:bodeguero))
    post inventario_compras_path, params: parametros_compra(bodega: @centro, lineas: [ [ @arroz, "1", "18" ] ],
                                                            foto: archivo_compra("factura.pdf", "application/pdf"))
    compra = sin_tenant { Compra.order(:id).last }
    follow_redirect!
    assert_select "img#imagen-factura", count: 0
    assert_select "a#enlace-factura[href=?]", foto_inventario_compra_path(compra), text: /PDF/

    get foto_inventario_compra_path(compra)
    assert_equal "application/pdf", response.media_type
    assert_match(/\Ainline; filename="factura\.pdf"/, response.headers["Content-Disposition"])
  end

  private
    def crear_compra(bodega, proveedor, referencia)
      con_tenant(bodega.empresa) do
        compra = Inventario::Compra.new(bodegas: Bodega.all, usuario: usuarios(:bodeguero), bodega_id: bodega.id, proveedor: proveedor,
                                        referencia: referencia, lineas: [ { producto_id: @arroz.id, cantidad: "1", costo: "18" } ])
        assert compra.guardar, compra.errors.full_messages.to_sentence
        compra.registro
      end
    end
end
