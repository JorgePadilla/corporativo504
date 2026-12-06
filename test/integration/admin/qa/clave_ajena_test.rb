require "test_helper"

# Hallazgo de QA: el admin de la empresa A creaba una cuenta global con una contraseña que él escogía; cuando la
# consola plataforma (o el admin de otra empresa) agregaba ese mismo correo, la alta ignoraba la contraseña nueva
# y el admin de A entraba a la otra empresa con la clave que él puso. Ahora nadie escoge la contraseña de una
# cuenta ajena: la cuenta nueva recibe por correo el enlace para fijarla.
class Admin::QaClaveAjenaTest < ActionDispatch::IntegrationTest
  test "el admin de A no debe poder entrar como admin de B con la contraseña que él fijó" do
    iniciar_sesion(usuarios(:admin))
    post admin_membresias_path, params: { membresia: { email: "duena.nueva@segunda.test", nombre: "Dueña", password: "clave-del-admin-de-a", rol: "cajero" } }
    assert_response :redirect
    cerrar_sesion

    iniciar_sesion(usuarios(:plataforma))
    post plataforma_empresa_admins_path(empresas(:secundaria)),
         params: { membresia: { email: "duena.nueva@segunda.test", nombre: "Dueña", password: "clave-que-escogio-plataforma" } }
    assert_redirected_to plataforma_empresa_path(empresas(:secundaria))
    cerrar_sesion

    post session_path, params: { email: "duena.nueva@segunda.test", password: "clave-del-admin-de-a" }
    patch seleccion_empresa_path, params: { empresa_id: empresas(:secundaria).id }
    get admin_membresias_path
    refute_equal 200, response.status, "con la clave que puso el admin de A se administra la empresa B"

    post session_path, params: { email: "duena.nueva@segunda.test", password: "clave-que-escogio-plataforma" }
    patch seleccion_empresa_path, params: { empresa_id: empresas(:secundaria).id }
    get admin_membresias_path
    refute_equal 200, response.status, "la clave que escribió plataforma tampoco debe abrir la cuenta"
  end
end
