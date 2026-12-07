require "test_helper"

# Configuración de las etiquetas de productos de la empresa activa (solo admin).
class Admin::EtiquetasTest < ActionDispatch::IntegrationTest
  test "el admin cambia a Code 128 y 100x50; la vista previa sigue lo guardado" do
    iniciar_sesion(usuarios(:admin))
    get admin_etiquetas_path
    assert_response :success
    assert_select "#pestanas-admin a[aria-current=page]", "Etiquetas"
    assert_select "#vista-previa-etiqueta .etiqueta--qr.etiqueta--50x25"

    patch admin_etiquetas_path, params: { empresa: { formato_etiqueta: "code128", tamano_etiqueta: "100x50" } }
    assert_redirected_to admin_etiquetas_path
    assert_equal %w[code128 100x50], empresas(:principal).reload.values_at(:formato_etiqueta, :tamano_etiqueta)
    assert_equal %w[qr 50x25], empresas(:secundaria).reload.values_at(:formato_etiqueta, :tamano_etiqueta)

    follow_redirect!
    assert_select "#vista-previa-etiqueta .etiqueta--code128.etiqueta--100x50 svg rect", minimum: 10
    assert_respuesta_aislada(empresas(:secundaria).razon_social)
  end

  test "un valor desconocido no se guarda" do
    iniciar_sesion(usuarios(:admin))
    patch admin_etiquetas_path, params: { empresa: { formato_etiqueta: "ean13" } }
    assert_response :unprocessable_content
    assert_equal "qr", empresas(:principal).reload.formato_etiqueta
    assert_select "#vista-previa-etiqueta .etiqueta--qr"
  end

  test "solo el admin la configura" do
    %i[supervisor cajero bodeguero].each do |rol|
      iniciar_sesion(usuarios(rol))
      get admin_etiquetas_path
      assert_response :forbidden, rol
      patch admin_etiquetas_path, params: { empresa: { formato_etiqueta: "code128" } }
      assert_response :forbidden, rol
    end
    assert_equal "qr", empresas(:principal).reload.formato_etiqueta
  end
end
