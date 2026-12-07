require "test_helper"

# Tienda que bajó de Pro a Básico con la bodega de su caja desactivada: la caja no cobra (Ventas::Cobrar), no anula
# ni hace notas de crédito (Kardex::BodegaInactiva), y la pantalla de bodegas es del módulo inventario. La
# administración de cajas (sin módulo) ofrece las bodegas activas de la tienda y deja reactivar la asignada.
class Admin::BodegaInactivaBasicoTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:secundaria)
    membresias(:cajero_segunda).update!(rol: "admin")
    con_tenant(@empresa) { bodegas(:segunda).update_columns(activa: false) } # quedó así del plan Pro
    assert_not tiendas(:segunda).modulo?(:inventario)
    iniciar_sesion(usuarios(:cajero_segunda))
  end

  def cobrar
    get pos_venta_path(cajas(:caja_segunda))
    token = css_select("input[name=token_cobro]").first["value"]
    post pos_cobros_path(cajas(:caja_segunda)), params: { lineas: [ { producto_id: productos(:clavos).id, cantidad: "1", descuento: "" } ],
                                                          forma: "efectivo", efectivo_recibido: "100", token_cobro: token }
  end

  def facturas = con_tenant(@empresa) { Factura.count }

  test "el admin de una tienda Básico reactiva la bodega de la caja desde Administración y la caja vuelve a cobrar" do
    assert_no_difference -> { facturas } do
      cobrar
    end
    assert_response :unprocessable_content

    get inventario_bodegas_path
    assert_response :forbidden # sin el módulo inventario no hay pantalla de bodegas

    get edit_admin_caja_path(cajas(:caja_segunda))
    assert_response :success
    assert_select "#bodega-inactiva", text: /Bodega Guamilito.*está inactiva/m
    assert_select "#form-caja" # el formulario sigue disponible (no el estado vacío "No hay bodegas")
    assert_select "select[name='caja[bodega_id]'] option", text: "Bodega Guamilito", count: 0

    patch reactivar_bodega_admin_caja_path(cajas(:caja_segunda))
    assert_redirected_to edit_admin_caja_path(cajas(:caja_segunda))
    assert_equal "Se reactivó Bodega Guamilito: Caja Guamilito vuelve a cobrar, anular y emitir notas de crédito.", flash[:notice]
    assert con_tenant(@empresa) { bodegas(:segunda).reload.activa? }

    # Repetir la petición no falla ni cambia nada.
    patch reactivar_bodega_admin_caja_path(cajas(:caja_segunda))
    assert_equal "Bodega Guamilito ya estaba activa.", flash[:notice]

    get edit_admin_caja_path(cajas(:caja_segunda))
    assert_select "#bodega-inactiva", count: 0
    assert_difference -> { facturas }, 1 do
      cobrar
    end
    assert_response :see_other
  end

  test "sin el módulo inventario la caja ofrece y acepta otra bodega activa de su tienda" do
    otra = con_tenant(@empresa) { Bodega.create!(tienda: tiendas(:segunda), nombre: "Bodega Patio") }

    get edit_admin_caja_path(cajas(:caja_segunda))
    assert_select "select[name='caja[bodega_id]'] option[value='#{otra.id}']", text: "Bodega Patio"

    patch admin_caja_path(cajas(:caja_segunda)), params: { caja: { bodega_id: otra.id } }
    assert_redirected_to admin_cajas_path
    assert_equal otra.id, con_tenant(@empresa) { cajas(:caja_segunda).reload.bodega_id }
  end

  test "solo el admin de la empresa: otra empresa da 404 y un rol sin gestionar_cajas da 403" do
    cerrar_sesion
    iniciar_sesion(usuarios(:admin))
    patch reactivar_bodega_admin_caja_path(cajas(:caja_segunda))
    assert_response :not_found
    assert_not con_tenant(@empresa) { bodegas(:segunda).reload.activa? }

    cerrar_sesion
    membresias(:cajero_segunda).update!(rol: "supervisor")
    iniciar_sesion(usuarios(:cajero_segunda))
    patch reactivar_bodega_admin_caja_path(cajas(:caja_segunda))
    assert_response :forbidden
    assert_not con_tenant(@empresa) { bodegas(:segunda).reload.activa? }
  end

  test "inventario no desactiva una bodega que usa una caja activa y dice cómo resolverlo" do
    cerrar_sesion
    iniciar_sesion(usuarios(:admin))
    patch inventario_bodega_path(bodegas(:norte)), params: { bodega: { activa: "0" } }
    assert_response :unprocessable_entity
    assert_select "#errores li", text: /la usa una caja activa \(Caja Norte\)\. Asígnele otra bodega en Administración › Cajas/
    assert con_tenant(empresas(:principal)) { bodegas(:norte).reload.activa? }
  end
end
