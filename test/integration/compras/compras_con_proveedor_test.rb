require "test_helper"

# Compras con proveedor registrado (llantera, cliente 2): el formulario ofrece los proveedores activos de la empresa,
# la compra guarda proveedor_id y el nombre como texto, el listado filtra por proveedor y el producto muestra sus
# últimas compras (garantías). El texto libre sigue sirviendo sin proveedor registrado.
class ComprasConProveedorTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper
  include ComprasPruebasHelper

  setup do
    @principal = empresas(:principal)
    @centro = bodegas(:centro)
    @norte = bodegas(:norte)
    @arroz = productos(:arroz)
    @cerveza = productos(:cerveza)
    @norteno = crear_proveedor("PR01", "Distribuidora de Llantas del Norte", rtn: "05019015123450", telefono: "2556-1200")
    @valle = crear_proveedor("PR02", "Importadora de Accesorios del Valle")
    @inactivo = crear_proveedor("VIEJO1", "Proveedor Dado de Baja", activo: false)
  end

  test "el bodeguero escoge un proveedor registrado: se guarda el id y su nombre, y se ve en listado, detalle y kardex" do
    iniciar_sesion(usuarios(:bodeguero))
    get new_inventario_compra_path
    assert_response :success
    assert_select "#inventario_compra_proveedor_id option", 3 # en blanco + los dos activos
    assert_select "#inventario_compra_proveedor_id option[value=?]", @norteno.id.to_s, text: "PR01 · Distribuidora de Llantas del Norte"
    assert_select "#inventario_compra_proveedor_id option", text: /Dado de Baja/, count: 0
    assert_select "#inventario_compra_proveedor:not([required])"

    post inventario_compras_path, params: con_proveedor(parametros_compra(bodega: @centro, proveedor: "", referencia: "F-100",
                                                                          lineas: [ [ @arroz, "4", "18.00" ] ]), @norteno)
    compra = sin_tenant { Compra.order(:id).last }
    assert_redirected_to inventario_compra_path(compra)
    assert_equal [ @norteno.id, "Distribuidora de Llantas del Norte" ], [ compra.proveedor_id, compra.proveedor ]
    assert_equal [ "Distribuidora de Llantas del Norte" ], sin_tenant { compra.movimientos.pluck(:proveedor) }

    follow_redirect!
    assert_select "h1", "Compra a Distribuidora de Llantas del Norte"
    assert_select "#proveedor-compra", "PR01 · Distribuidora de Llantas del Norte"
    assert_select "#encabezado-compra", text: /RTN 05019015123450 · 2556-1200/

    get inventario_compras_path
    assert_select "#compras a[href=?]", inventario_compra_path(compra), text: "PR01 · Distribuidora de Llantas del Norte"

    get inventario_producto_kardex_path(@arroz)
    assert_select "#kardex", text: /Distribuidora de Llantas del Norte/
  end

  test "con proveedor registrado se ignora el texto escrito; sin él, el texto libre sigue sirviendo" do
    iniciar_sesion(usuarios(:bodeguero))
    post inventario_compras_path, params: con_proveedor(parametros_compra(bodega: @centro, proveedor: "Texto que se ignora",
                                                                          lineas: [ [ @arroz, "1", "18" ] ]), @valle)
    registrada = sin_tenant { Compra.order(:id).last }
    assert_equal [ @valle.id, "Importadora de Accesorios del Valle" ], [ registrada.proveedor_id, registrada.proveedor ]

    post inventario_compras_path, params: parametros_compra(bodega: @centro, proveedor: "Ferretería de Paso", lineas: [ [ @cerveza, "2", "20" ] ])
    libre = sin_tenant { Compra.order(:id).last }
    assert_redirected_to inventario_compra_path(libre)
    assert_equal [ nil, "Ferretería de Paso" ], [ libre.proveedor_id, libre.proveedor ]
    follow_redirect!
    assert_select "#proveedor-compra", "Ferretería de Paso"

    # Sin proveedor registrado ni texto: el error de siempre
    post inventario_compras_path, params: parametros_compra(bodega: @centro, proveedor: "", lineas: [ [ @arroz, "1", "18" ] ])
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /Proveedor no puede estar en blanco/
  end

  test "un proveedor inactivo o un id mal escrito se rechaza: 422, nada guardado y sin caer al texto" do
    iniciar_sesion(usuarios(:bodeguero))
    [ @inactivo.id.to_s, "abc", "99999999", "1 OR 1=1" ].each do |id|
      assert_no_difference -> { sin_tenant { [ Compra.count, MovimientoInventario.count ].sum } } do
        post inventario_compras_path, params: con_proveedor(parametros_compra(bodega: @centro, proveedor: "Texto de respaldo",
                                                                              lineas: [ [ @arroz, "1", "18" ] ]), id)
      end
      assert_response :unprocessable_entity, id
      assert_select "#errores li", text: "Proveedor registrado no existe, está inactivo o es de otra empresa"
      assert_select "#inventario_compra_proveedor_id.border-error"
    end
    # Un proveedor_id como lista no llega (parámetro no permitido): vale el texto
    post inventario_compras_path, params: parametros_compra(bodega: @centro, proveedor: "Texto de respaldo", lineas: [ [ @arroz, "1", "18" ] ])
                                            .deep_merge(inventario_compra: { proveedor_id: [ @norteno.id.to_s ] })
    assert_response :redirect
    assert_nil sin_tenant { Compra.order(:id).last.proveedor_id }
  end

  test "aislamiento: un proveedor de otra empresa no se ofrece, no se acepta y no filtra el listado" do
    ajeno = con_tenant(empresas(:secundaria)) { Proveedor.create!(codigo: "ZZ88", nombre: "Ferretera Ajena de la Segunda") }
    propia = crear_compra(@centro, @norteno, "F-1")
    assert_aislado(Proveedor, propia: @principal, ajena: empresas(:secundaria))

    iniciar_sesion(usuarios(:admin))
    get new_inventario_compra_path
    assert_respuesta_aislada("Ferretera Ajena de la Segunda", "ZZ88")
    assert_select "#inventario_compra_proveedor_id option[value=?]", ajeno.id.to_s, count: 0

    assert_no_difference -> { sin_tenant { [ Compra.count, MovimientoInventario.count ].sum } } do
      post inventario_compras_path, params: con_proveedor(parametros_compra(bodega: @centro, proveedor: "Respaldo",
                                                                            lineas: [ [ @arroz, "1", "18" ] ]), ajeno)
    end
    assert_response :unprocessable_entity
    assert_select "#errores li", text: "Proveedor registrado no existe, está inactivo o es de otra empresa"
    assert_respuesta_aislada_422("Ferretera Ajena de la Segunda", "ZZ88")

    get inventario_compras_path
    assert_respuesta_aislada("Ferretera Ajena de la Segunda", "ZZ88")
    assert_select "#compras tbody tr", 1

    # Filtrar por el id ajeno no muestra nada (ni siquiera las compras propias) y no revela el proveedor
    get inventario_compras_path(proveedor_id: ajeno.id)
    assert_respuesta_aislada("Ferretera Ajena de la Segunda", "ZZ88")
    assert_select "#compras", count: 0

    get inventario_compras_path(proveedor_id: @norteno.id)
    assert_select "#compras a[href=?]", inventario_compra_path(propia)

    # Ni sin tenant (scripts): la bodega es de otra empresa que el proveedor
    compra = sin_tenant do
      Inventario::Compra.new(bodegas: Bodega.all, usuario: usuarios(:admin), bodega_id: @centro.id, proveedor_id: ajeno.id.to_s,
                             lineas: [ { producto_id: @arroz.id, cantidad: "1", costo: "18" } ])
    end
    assert_not sin_tenant { compra.valid? }
    assert compra.errors.key?(:proveedor_id)
  end

  test "el listado filtra por proveedor registrado y el filtro de texto sigue sirviendo" do
    del_norte = crear_compra(@centro, @norteno, "N-1")
    del_valle = crear_compra(@norte, @valle, "V-1")
    libre = crear_compra(@centro, "Compra Suelta de Mostrador", "S-1")

    iniciar_sesion(usuarios(:bodeguero))
    get inventario_compras_path
    assert_select "#compras tbody tr", 3
    assert_select "#proveedor_id option[value=?]", @inactivo.id.to_s, text: "VIEJO1 · Proveedor Dado de Baja (inactivo)"

    get inventario_compras_path(proveedor_id: @valle.id)
    assert_select "#compras tbody tr", 1
    assert_select "#compras a[href=?]", inventario_compra_path(del_valle)
    assert_select "#proveedor_id option[selected][value=?]", @valle.id.to_s
    assert_select "a", text: "Quitar"

    get inventario_compras_path(proveedor: "suelta")
    assert_select "#compras tbody tr", 1
    assert_select "#compras a[href=?]", inventario_compra_path(libre)

    get inventario_compras_path(proveedor: "llantas")
    assert_select "#compras a[href=?]", inventario_compra_path(del_norte)
    assert_select "#compras tbody tr", 1

    [ { proveedor_id: "abc" }, { proveedor_id: [ "1" ] }, { proveedor_id: "" }, { proveedor_id: "1e3" } ].each do |filtros|
      get inventario_compras_path(filtros)
      assert_response :success, filtros.inspect
      assert_select "#compras tbody tr", 3
    end

    # El listado de proveedores enlaza a sus compras
    get inventario_proveedores_path
    assert_select "#proveedores a[href=?]", inventario_compras_path(proveedor_id: @norteno.id), text: "1"
  end

  test "últimas compras del producto: fecha, proveedor, costo, cantidad y el enlace a la compra" do
    travel_to(Time.zone.local(2026, 11, 20, 10, 0)) { crear_compra(@centro, "Compra Suelta de Mostrador", "S-1", cantidad: "3", costo: "16.00") }
    reciente = travel_to(Time.zone.local(2026, 12, 2, 9, 0)) { crear_compra(@norte, @norteno, "N-77", cantidad: "6", costo: "17.25") }
    kardex!(@centro, @arroz, :ajuste, 1_000) # un ajuste no es compra

    iniciar_sesion(usuarios(:bodeguero))
    get edit_inventario_producto_path(@arroz)
    assert_response :success
    assert_select "#ultimas-compras h2", "Últimas compras"
    assert_select "#ultimas-compras tbody tr", 2
    assert_select "#ultimas-compras tbody tr:first-child" do
      assert_select "td", text: "02/12/2026"
      assert_select "td", text: "PR01 · Distribuidora de Llantas del Norte"
      assert_select "td", text: "Bodega Norte"
      assert_select "td", text: /6 UND/
      assert_select "td", text: "L 17.25"
      assert_select "a[href=?]", inventario_compra_path(reciente), text: "N-77"
    end
    assert_select "#ultimas-compras tbody tr:last-child td", text: "Compra Suelta de Mostrador"

    # Un producto sin compras
    get edit_inventario_producto_path(@cerveza)
    assert_select "#ultimas-compras", text: /aún no tiene compras/

    # Un bodeguero limitado a la Tienda Centro no ve la compra de la bodega norte
    membresias(:bodeguero).update!(tienda: tiendas(:centro))
    get edit_inventario_producto_path(@arroz)
    assert_select "#ultimas-compras tbody tr", 1
    assert_select "#ultimas-compras", text: /Distribuidora de Llantas del Norte/, count: 0
  end

  private
    def crear_proveedor(codigo, nombre, activo: true, **otros)
      con_tenant(@principal) { Proveedor.create!(codigo: codigo, nombre: nombre, activo: activo, **otros) }
    end

    def con_proveedor(parametros, proveedor)
      parametros.deep_merge(inventario_compra: { proveedor_id: proveedor.respond_to?(:id) ? proveedor.id.to_s : proveedor.to_s })
    end

    # proveedor: un Proveedor registrado o el nombre como texto.
    def crear_compra(bodega, proveedor, referencia, cantidad: "1", costo: "18")
      registrado = proveedor.is_a?(Proveedor)
      con_tenant(bodega.empresa) do
        compra = Inventario::Compra.new(bodegas: Bodega.all, usuario: usuarios(:bodeguero), bodega_id: bodega.id,
                                        proveedor: (proveedor unless registrado), proveedor_id: (proveedor.id.to_s if registrado),
                                        referencia: referencia, lineas: [ { producto_id: @arroz.id, cantidad: cantidad, costo: costo } ])
        assert compra.guardar, compra.errors.full_messages.to_sentence
        compra.registro
      end
    end

    # Como assert_respuesta_aislada, para el formulario devuelto con errores (422).
    def assert_respuesta_aislada_422(*textos)
      assert_response :unprocessable_entity
      textos.each { |texto| assert_not_includes response.body, texto }
    end
end
