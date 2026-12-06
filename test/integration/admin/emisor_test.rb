require "test_helper"

# Datos del emisor (Art. 10 num. 1): razón social, nombre comercial, RTN, dirección, teléfono y correo.
class Admin::EmisorTest < ActionDispatch::IntegrationTest
  setup { iniciar_sesion(usuarios(:admin)) }

  test "muestra los datos de la empresa activa y que están completos" do
    get admin_emisor_path

    assert_response :success
    assert_select "#datos-emisor", /Comercial La Principal, S. de R.L./
    assert_select "#datos-emisor", /0801-9012-345678/
    assert_select "#faltantes-emisor", count: 0
    assert_respuesta_aislada(empresas(:secundaria).razon_social, empresas(:secundaria).rtn)
  end

  test "actualiza los datos y avisa lo que falta según invoicehn" do
    patch admin_emisor_path, params: { empresa: { nombre_comercial: "Pulpería La Principal #2", rtn: "0801-9012-345679",
                                                  telefono: "", email: "nuevo@laprincipal.hn" } }
    assert_redirected_to admin_emisor_path

    empresa = empresas(:principal).reload
    assert_equal [ "Pulpería La Principal #2", "08019012345679", "", "nuevo@laprincipal.hn" ],
                 empresa.values_at(:nombre_comercial, :rtn, :telefono, :email)

    follow_redirect!
    assert_select "#faltantes-emisor", /número telefónico/
    assert_equal [ "número telefónico (Art. 10 num. 1 lit. e)" ], empresa.faltantes_emisor
  end

  test "rechaza un RTN que no tiene 14 dígitos o que es de otra empresa" do
    patch admin_emisor_path, params: { empresa: { rtn: "0801" } }
    assert_response :unprocessable_content

    patch admin_emisor_path, params: { empresa: { rtn: empresas(:secundaria).rtn } }
    assert_response :unprocessable_content
    assert_equal "08019012345678", empresas(:principal).reload.rtn
  end

  test "sin RTN el aviso lo pide" do
    empresas(:principal).update!(rtn: nil)
    assert_includes empresas(:principal).faltantes_emisor, "RTN de 14 dígitos (Art. 10 num. 1 lit. a)"

    get admin_root_path
    assert_select "#avisos-admin", /RTN de 14 dígitos/
  end

  test "el admin no edita la activación de su empresa (es de la consola plataforma)" do
    patch admin_emisor_path, params: { empresa: { activa: "0", razon_social: "Comercial La Principal" } }
    assert_redirected_to admin_emisor_path
    assert empresas(:principal).reload.activa
  end
end
