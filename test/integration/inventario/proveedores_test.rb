require "test_helper"

# Proveedores (llantera, cliente 2): listado con búsqueda y estado, crear, editar y desactivar (no se borran).
# Permisos: gestionar_proveedores (admin y bodeguero) crea y edita; el listado lo ve también quien registra compras.
class Inventario::ProveedoresTest < ActionDispatch::IntegrationTest
  include InventarioPruebasHelper

  setup do
    @principal = empresas(:principal)
  end

  test "el bodeguero crea, busca, edita y desactiva un proveedor" do
    iniciar_sesion(usuarios(:bodeguero))
    get inventario_proveedores_path
    assert_response :success
    assert_select "[data-ilustracion]"
    assert_select "h2, h3, p", text: "Todavía no hay proveedores"

    get new_inventario_proveedor_path
    assert_response :success
    assert_select "#form-proveedor input[name='proveedor[codigo]']"

    assert_difference -> { con_tenant(@principal) { Proveedor.count } }, 1 do
      post inventario_proveedores_path, params: { proveedor: { codigo: " pr01 ", nombre: "  Distribuidora de Llantas   del Norte ",
                                                               rtn: "0501-1990-123456", telefono: " 2556-1200 ", contacto: "Ventas",
                                                               notas: "Garantía de 30 días", activo: "1" } }
    end
    proveedor = con_tenant(@principal) { Proveedor.find_by!(codigo: "PR01") }
    assert_redirected_to inventario_proveedores_path(q: "PR01", estado: "todos")
    assert_equal "Proveedor PR01 · Distribuidora de Llantas del Norte guardado.", flash[:notice]
    assert_equal [ "Distribuidora de Llantas del Norte", "05011990123456", "2556-1200", "Ventas", true ],
                 [ proveedor.nombre, proveedor.rtn, proveedor.telefono, proveedor.contacto, proveedor.activo ]
    assert_equal @principal.id, proveedor.empresa_id

    crear_proveedor("PR02", "Importadora de Accesorios del Valle")
    crear_proveedor("XYZ9", "Comercial Inactiva", activo: false)

    get inventario_proveedores_path
    assert_select "#proveedores tbody tr", 2
    assert_select "#proveedores", text: /PR01.*Distribuidora de Llantas del Norte/m
    assert_select "#proveedores", text: /Comercial Inactiva/, count: 0
    assert_select "#menu-inventario a[href=?]", inventario_proveedores_path, text: "Proveedores"

    get inventario_proveedores_path(q: "pr02")
    assert_select "#proveedores tbody tr", 1
    assert_select "#proveedores", text: /Importadora de Accesorios del Valle/

    get inventario_proveedores_path(q: "llantas")
    assert_select "#proveedores tbody tr", 1
    assert_select "#proveedores", text: /PR01/

    get inventario_proveedores_path(estado: "inactivos")
    assert_select "#proveedores tbody tr", 1
    assert_select "#proveedores", text: /XYZ9.*Inactivo/m

    get inventario_proveedores_path(estado: "todos")
    assert_select "#proveedores tbody tr", 3

    # % y _ se buscan como letras; filtros mal formados no revientan
    get inventario_proveedores_path(q: "%")
    assert_select "#proveedores tbody td", text: "No hay proveedores con ese filtro."
    [ { q: [ "a" ] }, { estado: "x" }, { estado: [ "todos" ] }, { pagina: "99999999999999999999" } ].each do |filtros|
      get inventario_proveedores_path(filtros)
      assert_response :success, filtros.inspect
    end

    get edit_inventario_proveedor_path(proveedor)
    assert_response :success
    assert_select "#proveedor_codigo[value='PR01']"
    patch inventario_proveedor_path(proveedor), params: { proveedor: { nombre: "Distribuidora del Norte", activo: "0" } }
    assert_redirected_to inventario_proveedores_path(q: "PR01", estado: "todos")
    proveedor.reload
    assert_equal [ "Distribuidora del Norte", false ], [ proveedor.nombre, proveedor.activo ]

    get inventario_proveedores_path
    assert_select "#proveedores", text: /Distribuidora del Norte/, count: 0
  end

  test "errores de validación: 422 con el mensaje, código repetido o con guion, RTN corto" do
    crear_proveedor("PR01", "Distribuidora de Llantas del Norte")
    iniciar_sesion(usuarios(:admin))

    assert_no_difference -> { con_tenant(@principal) { Proveedor.count } } do
      post inventario_proveedores_path, params: { proveedor: { codigo: "pr01", nombre: "Otro" } }
      assert_response :unprocessable_entity
      assert_select "#errores li", text: /Código ya está en uso/

      post inventario_proveedores_path, params: { proveedor: { codigo: "PR-02", nombre: "Otro" } }
      assert_response :unprocessable_entity
      assert_select "#errores li", text: /Código solo puede llevar letras sin tilde y números/

      post inventario_proveedores_path, params: { proveedor: { codigo: "PR02", nombre: "", rtn: "123" } }
      assert_response :unprocessable_entity
      assert_select "#errores li", text: /Nombre/
      assert_select "#errores li", text: /RTN/
      assert_select "#proveedor_codigo[value='PR02']"
    end

    [ { proveedor: "x" }, { proveedor: [ "x" ] } ].each do |parametros|
      post inventario_proveedores_path, params: parametros
      assert_response :bad_request
    end
  end

  test "desde el formulario de compra: + Nuevo proveedor vuelve a la compra con el proveedor escogido" do
    iniciar_sesion(usuarios(:bodeguero))
    get new_inventario_compra_path
    assert_select "a#nuevo-proveedor[href=?]", new_inventario_proveedor_path(volver: "compra")

    get new_inventario_proveedor_path(volver: "compra")
    assert_select "#form-proveedor input[type=hidden][name=volver][value=compra]"
    post inventario_proveedores_path, params: { volver: "compra", proveedor: { codigo: "PR07", nombre: "Llantas del Puerto", activo: "1" } }
    proveedor = con_tenant(@principal) { Proveedor.find_by!(codigo: "PR07") }
    assert_redirected_to new_inventario_compra_path(proveedor_id: proveedor.id)

    follow_redirect!
    assert_select "#inventario_compra_proveedor_id option[selected][value=?]", proveedor.id.to_s, text: "PR07 · Llantas del Puerto"
  end

  test "matriz de acceso: cajero y supervisor 403 (y sin menú); admin y bodeguero pueden" do
    proveedor = crear_proveedor("PR01", "Distribuidora de Llantas del Norte")
    rutas = [
      [ :get, inventario_proveedores_path ],
      [ :get, new_inventario_proveedor_path ],
      [ :post, inventario_proveedores_path, { proveedor: { codigo: "NUEVO", nombre: "Nuevo proveedor" } } ],
      [ :get, edit_inventario_proveedor_path(proveedor) ],
      [ :patch, inventario_proveedor_path(proveedor), { proveedor: { nombre: "Cambiado" } } ]
    ]

    %i[cajero supervisor].each do |rol|
      iniciar_sesion(usuarios(rol))
      assert_no_difference -> { con_tenant(@principal) { Proveedor.count } } do
        rutas.each do |verbo, ruta, parametros|
          public_send(verbo, ruta, params: parametros || {})
          assert_response :forbidden, "#{rol} no debería poder #{verbo.upcase} #{ruta}"
        end
      end
      get inventario_root_path
      assert_select "#menu-inventario a", text: "Proveedores", count: 0
      cerrar_sesion
    end
    assert_equal "Distribuidora de Llantas del Norte", proveedor.reload.nombre

    %i[admin bodeguero].each do |rol|
      iniciar_sesion(usuarios(rol))
      rutas.each do |verbo, ruta, parametros|
        public_send(verbo, ruta, params: parametros || {})
        assert_includes [ 200, 302, 303 ], response.status, "#{rol} debería poder #{verbo.upcase} #{ruta}"
      end
      cerrar_sesion
      con_tenant(@principal) { Proveedor.where(codigo: "NUEVO").delete_all }
    end
  end

  test "un plan sin el módulo inventario no abre proveedores" do
    membresias(:cajero_segunda).update!(rol: "bodeguero")
    iniciar_sesion(usuarios(:cajero_segunda))
    [ inventario_proveedores_path, new_inventario_proveedor_path ].each do |ruta|
      get ruta
      assert_response :forbidden
    end
  end

  test "aislamiento: los proveedores de otra empresa no se listan ni se editan (404)" do
    ajeno = con_tenant(empresas(:secundaria)) { Proveedor.create!(codigo: "ZZ88", nombre: "Ferretera Ajena de la Segunda") }
    crear_proveedor("PR01", "Distribuidora de Llantas del Norte")
    assert_aislado(Proveedor, propia: @principal, ajena: empresas(:secundaria))

    iniciar_sesion(usuarios(:admin))
    get inventario_proveedores_path(estado: "todos")
    assert_select "#proveedores tbody tr", 1
    assert_respuesta_aislada("Ferretera Ajena de la Segunda", "ZZ88")

    get inventario_proveedores_path(q: "Ajena")
    assert_respuesta_aislada("Ferretera Ajena de la Segunda", "ZZ88")

    get edit_inventario_proveedor_path(ajeno)
    assert_response :not_found
    patch inventario_proveedor_path(ajeno), params: { proveedor: { nombre: "Tomado" } }
    assert_response :not_found
    assert_equal "Ferretera Ajena de la Segunda", sin_tenant { ajeno.reload.nombre }

    # El mismo código en la empresa propia sí se puede (único por empresa)
    post inventario_proveedores_path, params: { proveedor: { codigo: "ZZ88", nombre: "Propio con el mismo código" } }
    assert_response :redirect
    assert con_tenant(@principal) { Proveedor.exists?(codigo: "ZZ88") }
  end

  private
    def crear_proveedor(codigo, nombre, activo: true)
      con_tenant(@principal) { Proveedor.create!(codigo: codigo, nombre: nombre, activo: activo) }
    end
end
