require "test_helper"

class SeguridadParametrosMalformadosAdminTest < ActionDispatch::IntegrationTest
  setup { iniciar_sesion(usuarios(:admin)) }

  test "tienda_id como lista en nueva caja no da 500" do
    get new_admin_caja_path, params: { tienda_id: [ "1" ] }
    assert_response :success
  end

  test "caja_id como hash en nuevo rango CAI no da 500" do
    get new_admin_cai_rango_path, params: { caja_id: { "a" => "b" } }
    assert_response :success
  end
end
