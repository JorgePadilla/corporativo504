require "test_helper"

# Criterios de docs/PLAN.md (Roles): "Un cajero intenta ver reportes o ajustar inventario → Acceso denegado"
# y la matriz de permisos completa por rol (docs/DECISIONES.md) en la administración y la consola plataforma.
class Admin::RolesTest < ActionDispatch::IntegrationTest
  # Cada ruta de la administración de la empresa, con un verbo y parámetros válidos para un admin.
  def solicitudes_admin
    [
      [ :get, admin_root_path ],
      [ :get, admin_membresias_path ],
      [ :get, new_admin_membresia_path ],
      [ :post, admin_membresias_path, { membresia: { email: "nuevo@principal.test", nombre: "Nuevo", rol: "cajero" } } ],
      [ :get, edit_admin_membresia_path(membresias(:bodeguero)) ],
      [ :patch, admin_membresia_path(membresias(:bodeguero)), { membresia: { rol: "admin", tienda_id: "" } } ],
      [ :patch, estado_admin_membresia_path(membresias(:bodeguero)) ],
      [ :get, admin_tiendas_path ],
      [ :get, new_admin_tienda_path ],
      [ :post, admin_tiendas_path, { tienda: { nombre: "Tienda Sur", establecimiento: "002" } } ],
      [ :get, edit_admin_tienda_path(tiendas(:centro)) ],
      [ :patch, admin_tienda_path(tiendas(:centro)), { tienda: { nombre: "Cambiada" } } ],
      [ :get, admin_cajas_path ],
      [ :get, new_admin_caja_path ],
      [ :post, admin_cajas_path, { caja: { tienda_id: tiendas(:centro).id, bodega_id: bodegas(:centro).id, nombre: "Caja 9", punto_emision: "009" } } ],
      [ :get, edit_admin_caja_path(cajas(:caja1)) ],
      [ :patch, admin_caja_path(cajas(:caja1)), { caja: { nombre: "Cambiada" } } ],
      [ :get, admin_cai_rangos_path ],
      [ :get, new_admin_cai_rango_path ],
      [ :post, admin_cai_rangos_path, { cai_rango: { caja_id: cajas(:caja2).id, cai: "CAI-NUEVO", tipo_documento: "nota_credito",
                                                    rango_inicial: 1, rango_final: 100, fecha_limite: Date.current + 90 } } ],
      [ :get, edit_admin_cai_rango_path(cai_rangos(:caja2_factura)) ],
      [ :patch, admin_cai_rango_path(cai_rangos(:caja2_factura)), { cai_rango: { rango_final: 400 } } ],
      [ :patch, estado_admin_cai_rango_path(cai_rangos(:caja2_factura)) ],
      [ :get, admin_emisor_path ],
      [ :get, edit_admin_emisor_path ],
      [ :patch, admin_emisor_path, { empresa: { telefono: "9999-0000" } } ]
    ]
  end

  def solicitudes_plataforma
    [
      [ :get, plataforma_root_path ],
      [ :get, new_plataforma_empresa_path ],
      [ :post, plataforma_empresas_path, { empresa: { razon_social: "Empresa Nueva, S. A." } } ],
      [ :get, plataforma_empresa_path(empresas(:secundaria)) ],
      [ :get, edit_plataforma_empresa_path(empresas(:secundaria)) ],
      [ :patch, plataforma_empresa_path(empresas(:secundaria)), { empresa: { razon_social: "Cambiada" } } ],
      [ :patch, estado_plataforma_empresa_path(empresas(:secundaria)) ],
      [ :get, new_plataforma_empresa_tienda_path(empresas(:secundaria)) ],
      [ :post, plataforma_empresa_tiendas_path(empresas(:secundaria)), { tienda: { nombre: "Otra", establecimiento: "005", plan: "pro" } } ],
      [ :get, edit_plataforma_empresa_tienda_path(empresas(:secundaria), tiendas(:segunda)) ],
      [ :patch, plataforma_empresa_tienda_path(empresas(:secundaria), tiendas(:segunda)), { tienda: { plan: "total" } } ],
      [ :get, new_plataforma_empresa_admin_path(empresas(:secundaria)) ],
      [ :post, plataforma_empresa_admins_path(empresas(:secundaria)), { membresia: { email: "x@y.test", nombre: "X" } } ]
    ]
  end

  def pedir(verbo, ruta, parametros = nil)
    public_send(verbo, ruta, params: parametros)
  end

  # Lo que nadie sin permiso debe poder cambiar (se compara antes y después).
  def foto_de_datos
    sin_tenant do
      {
        usuarios: Usuario.count, membresias: Membresia.order(:id).pluck(:id, :rol, :activa, :tienda_id),
        tiendas: Tienda.order(:id).pluck(:id, :nombre, :plan, :establecimiento), cajas: Caja.order(:id).pluck(:id, :nombre),
        cai: CaiRango.order(:id).pluck(:id, :rango_final, :activo), empresas: Empresa.order(:id).pluck(:id, :razon_social, :activa, :telefono)
      }
    end
  end

  # Todas las rutas reales del frente reportes, con sus exportaciones (Excel, PDF y los archivos del SAR).
  def rutas_de_reportes
    fecha = Date.current.iso8601
    [ reportes_root_path, reportes_cierre_path(periodo: "mes", fecha: fecha), reportes_cierre_path(format: :xlsx),
      reportes_cierre_path(format: :pdf), reportes_diferencias_path(periodo: "semana"), reportes_diferencias_path(format: :xlsx),
      reportes_diferencias_path(format: :pdf), reportes_sar_root_path, reportes_sar_documentos_path(fecha: fecha),
      reportes_sar_documentos_path(fecha: fecha, format: :txt), reportes_sar_no_usados_path, reportes_sar_no_usados_path(format: :txt),
      reportes_sar_resumen_path(fecha: fecha), reportes_sar_resumen_path(fecha: fecha, format: :pdf),
      reportes_sar_resumen_path(fecha: fecha, format: :xlsx) ]
  end

  test "criterio (parte 1): el cajero no ve reportes ni la administración (acceso denegado)" do
    iniciar_sesion(usuarios(:cajero))

    get reportes_root_path
    assert_response :forbidden
    assert_select "h2", "Acceso denegado"
    rutas_de_reportes.each do |ruta|
      get ruta
      assert_response :forbidden, "el cajero entró a #{ruta}"
    end
    get root_path
    assert_select "a[href=?]", reportes_root_path, count: 0

    # Tampoco entra a la administración (usuarios, CAI, etc.).
    get admin_cai_rangos_path
    assert_response :forbidden
  end

  # Parte 2 del criterio, contra las rutas reales del frente inventario (resources :ajustes).
  test "criterio (parte 2): el cajero no ajusta inventario (acceso denegado)" do
    refute Permisos.permite?(membresias(:cajero).rol, :ajustar_inventario)
    assert Permisos.permite?(membresias(:bodeguero).rol, :ajustar_inventario)

    iniciar_sesion(usuarios(:cajero))
    antes = sin_tenant { [ MovimientoInventario.where(tipo: "ajuste").count, Existencia.order(:id).pluck(:id, :cantidad_milesimas) ] }

    get new_inventario_ajuste_path
    assert_response :forbidden, "GET de la pantalla de ajustes debe negarse al cajero"
    assert_select "h2", "Acceso denegado"
    get new_inventario_ajuste_path(producto_id: productos(:arroz).id, bodega_id: bodegas(:centro).id)
    assert_response :forbidden

    post inventario_ajustes_path, params: { inventario_ajuste: { bodega_id: bodegas(:centro).id, producto_id: productos(:arroz).id,
                                                                 sentido: "sumar", cantidad: "5", nota: "ajuste del cajero" } }
    assert_response :forbidden, "POST de un ajuste debe negarse al cajero"
    assert_equal antes, sin_tenant { [ MovimientoInventario.where(tipo: "ajuste").count, Existencia.order(:id).pluck(:id, :cantidad_milesimas) ] }

    # El mismo ajuste lo hace el bodeguero (la ruta existe y funciona; al cajero se le niega por su rol).
    cerrar_sesion
    iniciar_sesion(usuarios(:bodeguero))
    post inventario_ajustes_path, params: { inventario_ajuste: { bodega_id: bodegas(:centro).id, producto_id: productos(:arroz).id,
                                                                 sentido: "sumar", cantidad: "5", nota: "conteo físico" } }
    assert_redirected_to inventario_producto_kardex_path(productos(:arroz), bodega_id: bodegas(:centro).id)
    assert_equal 5_000, sin_tenant { Existencia.find_by!(bodega: bodegas(:centro), producto: productos(:arroz)).cantidad_milesimas }
  end

  test "matriz: solo el admin entra a la administración; supervisor, cajero y bodeguero reciben 403 en cada ruta" do
    %i[supervisor cajero bodeguero].each do |usuario|
      iniciar_sesion(usuarios(usuario))
      antes = foto_de_datos

      solicitudes_admin.each do |verbo, ruta, parametros|
        pedir(verbo, ruta, parametros)
        assert_response :forbidden, "#{usuario}: #{verbo.upcase} #{ruta} debía negarse"
      end
      assert_equal antes, foto_de_datos, "#{usuario} cambió datos sin permiso"

      get root_path
      assert_select "a[href=?]", admin_root_path, count: 0
      cerrar_sesion
    end
  end

  test "matriz: el admin entra a cada ruta de la administración" do
    iniciar_sesion(usuarios(:admin))
    get root_path
    assert_select "a[href=?]", admin_root_path

    solicitudes_admin.each do |verbo, ruta, parametros|
      pedir(verbo, ruta, parametros)
      refute_includes [ 403, 404, 500 ], response.status, "admin: #{verbo.upcase} #{ruta} respondió #{response.status}"
    end
  end

  test "matriz: la consola plataforma niega a todos los roles de empresa y a quien no tiene membresía" do
    %i[admin supervisor cajero bodeguero dueno sin_membresia].each do |usuario|
      iniciar_sesion(usuarios(usuario))
      antes = foto_de_datos

      solicitudes_plataforma.each do |verbo, ruta, parametros|
        pedir(verbo, ruta, parametros)
        assert_response :forbidden, "#{usuario}: #{verbo.upcase} #{ruta} debía negarse"
      end
      assert_equal antes, foto_de_datos, "#{usuario} cambió datos de la plataforma"
      cerrar_sesion
    end
  end

  test "matriz: el usuario plataforma entra a cada ruta de la consola" do
    iniciar_sesion(usuarios(:plataforma))

    solicitudes_plataforma.each do |verbo, ruta, parametros|
      pedir(verbo, ruta, parametros)
      refute_includes [ 403, 404, 500 ], response.status, "plataforma: #{verbo.upcase} #{ruta} respondió #{response.status}"
    end
  end

  test "multiempresa: admin en la empresa A y cajero en la B; en cada una solo los permisos de esa membresía" do
    iniciar_sesion(usuarios(:dueno), empresa: empresas(:principal))
    get admin_membresias_path
    assert_response :success
    get admin_cai_rangos_path
    assert_response :success

    patch seleccion_empresa_path, params: { empresa_id: empresas(:secundaria).id }
    solicitudes_admin.select { |verbo, _| verbo == :get }.each do |_verbo, ruta|
      get ruta
      assert_response :forbidden, "como cajero en la secundaria: GET #{ruta}"
    end
    patch admin_emisor_path, params: { empresa: { telefono: "0000-0000" } }
    assert_response :forbidden
    assert_equal "2550-1122", empresas(:secundaria).reload.telefono
    get plataforma_root_path
    assert_response :forbidden
  end
end
