require "test_helper"

class SeguridadByteNuloEnContrasenaTest < ActionDispatch::IntegrationTest
  test "login con byte nulo en la contraseña no da 500" do
    post session_path, params: { email: usuarios(:cajero).email, password: "a\u0000b" }
    assert_redirected_to new_session_path
  end

  test "contraseña nueva con byte nulo no da 500" do
    token = usuarios(:cajero).password_reset_token
    patch password_path(token), params: { password: "clave\u0000nueva1", password_confirmation: "clave\u0000nueva1" }
    assert_response :unprocessable_entity
  end
end
