require "test_helper"

# QA caja: /caja oculta las cajas de tiendas desactivadas; tampoco se abre un turno en ellas por URL.
class CajaTiendaInactivaTest < ActionDispatch::IntegrationTest
  test "no se abre turno en una caja de una tienda desactivada" do
    con_tenant(empresas(:principal)) { tiendas(:norte).update_columns(activa: false) }
    iniciar_sesion(usuarios(:admin))

    post caja_abrir_path(cajas(:caja_norte)), params: { apertura: { fondo_inicial: "100" } }
    assert_response :unprocessable_entity
    assert_select "#error-apertura", /está desactivada/
    assert_nil con_tenant(empresas(:principal)) { cajas(:caja_norte).sesion_abierta },
               "se abrió un turno en la caja de una tienda desactivada"
  end
end
