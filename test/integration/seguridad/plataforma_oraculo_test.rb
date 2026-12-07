require "test_helper"

class SeguridadPlataformaOraculoTest < ActionDispatch::IntegrationTest
  test "un admin recibe 403 tanto con un id de empresa que existe como con uno que no" do
    iniciar_sesion(usuarios(:admin))
    get plataforma_empresa_path(empresas(:secundaria))
    existe = response.status
    get plataforma_empresa_path(id: 999_999_999)
    assert_equal [ 403, 403 ], [ existe, response.status ]
  end
end
