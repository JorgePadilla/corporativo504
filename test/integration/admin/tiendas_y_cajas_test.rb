require "test_helper"

# Tiendas (establecimiento SAR único) y cajas (punto de emisión único por tienda, con su bodega).
class Admin::TiendasYCajasTest < ActionDispatch::IntegrationTest
  setup { iniciar_sesion(usuarios(:admin)) }

  test "lista tiendas y cajas solo de la empresa activa" do
    get admin_tiendas_path
    assert_response :success
    assert_select "#tiendas-admin", /Tienda Centro/
    assert_select "#tiendas-admin", /Tienda Norte/
    assert_respuesta_aislada(tiendas(:segunda).nombre, tiendas(:segunda).direccion)

    get admin_cajas_path
    assert_response :success
    assert_select "#cajas-admin", /000-001-01/
    assert_select "#cajas-admin", /Caja Norte/
    assert_respuesta_aislada(cajas(:caja_segunda).nombre, bodegas(:segunda).nombre)
  end

  test "crea una tienda con su bodega; el plan y los módulos no se tocan desde aquí" do
    assert_difference -> { con_tenant(empresas(:principal)) { Tienda.count } } => 1,
                      -> { con_tenant(empresas(:principal)) { Bodega.count } } => 1 do
      post admin_tiendas_path, params: { tienda: { nombre: "Tienda Sur", establecimiento: "002", direccion: "Col. Sur",
                                                   plan: "total", modulos_activos: [ "reportes" ] } }
    end
    assert_redirected_to admin_tiendas_path

    con_tenant(empresas(:principal)) do
      tienda = Tienda.find_by!(establecimiento: "002")
      assert_equal [ "Tienda Sur", "basico", [] ], [ tienda.nombre, tienda.plan, tienda.modulos_activos ]
      assert_equal [ "Bodega Tienda Sur" ], tienda.bodegas.pluck(:nombre)
    end
  end

  test "el establecimiento es único en la empresa y de 3 dígitos" do
    assert_no_difference -> { con_tenant(empresas(:principal)) { Tienda.count } } do
      post admin_tiendas_path, params: { tienda: { nombre: "Repetida", establecimiento: "001" } }
    end
    assert_response :unprocessable_content
    assert_select "#errores", /Código de establecimiento ya está en uso/

    post admin_tiendas_path, params: { tienda: { nombre: "Otra", establecimiento: "12" } }
    assert_response :unprocessable_content
  end

  test "edita la tienda; con rangos CAI su establecimiento ya no cambia" do
    patch admin_tienda_path(tiendas(:norte)), params: { tienda: { nombre: "Norte Renovada", direccion: "Col. Kennedy, bloque 2" } }
    assert_redirected_to admin_tiendas_path
    assert_equal "Norte Renovada", sin_tenant { tiendas(:norte).reload.nombre }

    patch admin_tienda_path(tiendas(:norte)), params: { tienda: { establecimiento: "007" } }
    assert_response :unprocessable_content
    assert_select "#errores", /rangos CAI/
    assert_equal "001", sin_tenant { tiendas(:norte).reload.establecimiento }
  end

  test "el módulo demo no aparece al editar la tienda desde el admin (solo lo marca la consola plataforma)" do
    get edit_admin_tienda_path(tiendas(:centro))
    assert_response :success
    assert_select "#tienda_modulo_demo", count: 0
  end

  test "una tienda o caja de otra empresa no se ve ni se cambia (404)" do
    get edit_admin_tienda_path(tiendas(:segunda))
    assert_response :not_found
    patch admin_tienda_path(tiendas(:segunda)), params: { tienda: { nombre: "Robada" } }
    assert_response :not_found

    get edit_admin_caja_path(cajas(:caja_segunda))
    assert_response :not_found
    patch admin_caja_path(cajas(:caja_segunda)), params: { caja: { nombre: "Robada" } }
    assert_response :not_found

    sin_tenant do
      assert_equal "Ferretería Guamilito", tiendas(:segunda).reload.nombre
      assert_equal "Caja Guamilito", cajas(:caja_segunda).reload.nombre
    end
  end

  test "crea una caja con punto de emisión único en su tienda y bodega de la misma tienda" do
    assert_difference -> { con_tenant(empresas(:principal)) { Caja.count } } => 1 do
      post admin_cajas_path, params: { caja: { tienda_id: tiendas(:norte).id, bodega_id: bodegas(:norte).id, nombre: "Caja Norte 2", punto_emision: "002" } }
    end
    assert_redirected_to admin_cajas_path
    assert_match "001-002-01", flash[:notice]

    # Repetido en la misma tienda: no.
    post admin_cajas_path, params: { caja: { tienda_id: tiendas(:centro).id, bodega_id: bodegas(:centro).id, nombre: "Repetida", punto_emision: "001" } }
    assert_response :unprocessable_content
    assert_select "#errores", /Punto de emisión ya está en uso/

    # Bodega de otra tienda: no.
    post admin_cajas_path, params: { caja: { tienda_id: tiendas(:centro).id, bodega_id: bodegas(:norte).id, nombre: "Cruzada", punto_emision: "005" } }
    assert_response :unprocessable_content
    assert_select "#errores", /misma tienda/
  end

  test "una caja no usa tienda ni bodega de otra empresa" do
    assert_no_difference -> { sin_tenant { Caja.count } } do
      post admin_cajas_path, params: { caja: { tienda_id: tiendas(:segunda).id, bodega_id: bodegas(:segunda).id, nombre: "Ajena", punto_emision: "007" } }
    end
    assert_response :not_found

    assert_no_difference -> { sin_tenant { Caja.count } } do
      post admin_cajas_path, params: { caja: { tienda_id: tiendas(:centro).id, bodega_id: bodegas(:segunda).id, nombre: "Ajena", punto_emision: "007" } }
    end
    assert_response :unprocessable_content
  end

  test "con rangos CAI la caja no cambia de punto de emisión; sin ellos sí" do
    patch admin_caja_path(cajas(:caja1)), params: { caja: { punto_emision: "009" } }
    assert_response :unprocessable_content
    assert_equal "001", sin_tenant { cajas(:caja1).reload.punto_emision }

    nueva = con_tenant(empresas(:principal)) { Caja.create!(tienda: tiendas(:norte), bodega: bodegas(:norte), nombre: "Sin CAI", punto_emision: "003") }
    patch admin_caja_path(nueva), params: { caja: { punto_emision: "004", nombre: "Caja 4" } }
    assert_redirected_to admin_cajas_path
    assert_equal [ "004", "Caja 4" ], sin_tenant { nueva.reload.values_at(:punto_emision, :nombre) }
  end
end
