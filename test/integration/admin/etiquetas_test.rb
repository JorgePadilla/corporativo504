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

  test "4x6: el admin la deja como tamaño de la empresa y la vista previa la sigue" do
    iniciar_sesion(usuarios(:admin))
    get admin_etiquetas_path
    assert_select "input[type=radio][name='empresa[tamano_etiqueta]'][value='100x150']"

    patch admin_etiquetas_path, params: { empresa: { tamano_etiqueta: "100x150" } }
    assert_redirected_to admin_etiquetas_path
    assert_equal "100x150", empresas(:principal).reload.tamano_etiqueta
    follow_redirect!
    assert_select "#vista-previa-etiqueta .etiqueta--qr.etiqueta--100x150 svg path"
    assert_select "#vista-previa-etiqueta", /4 × 6 pulgadas/

    # Al imprimir, ese es el tamaño por defecto.
    get inventario_producto_etiquetas_path(productos(:arroz))
    assert_includes response.body, "size: 101.6mm 152.4mm"
  end

  test "clave del costo: se guarda en mayúsculas, muestra el ejemplo, se valida y vacía se quita" do
    iniciar_sesion(usuarios(:admin))
    get admin_etiquetas_path
    assert_select "input#empresa_clave_costo[maxlength='10']"
    assert_select "#ayuda-clave-costo", /1\.ª es el 1.*10\.ª el 0/m
    assert_select "#ejemplo-clave-costo strong", "MLIO" # MURCIELAGO, L 1,750

    patch admin_etiquetas_path, params: { empresa: { clave_costo: " abcdefghij " } }
    assert_redirected_to admin_etiquetas_path
    assert_equal "ABCDEFGHIJ", empresas(:principal).reload.clave_costo
    assert_nil empresas(:secundaria).reload.clave_costo
    follow_redirect!
    assert_select "#ejemplo-clave-costo strong", "ABCDEFGHIJ"
    assert_select "#ejemplo-clave-costo strong", "AGEJ"

    patch admin_etiquetas_path, params: { empresa: { clave_costo: "AABBCCDDEE" } }
    assert_response :unprocessable_content
    assert_select "#errores li", /Clave del costo no puede repetir letras/
    assert_select "input#empresa_clave_costo[aria-invalid=true]"
    patch admin_etiquetas_path, params: { empresa: { clave_costo: "CORTA" } }
    assert_response :unprocessable_content
    assert_select "#errores li", /Clave del costo debe tener 10 letras sin tilde/
    assert_equal "ABCDEFGHIJ", empresas(:principal).reload.clave_costo

    patch admin_etiquetas_path, params: { empresa: { clave_costo: "" } }
    assert_redirected_to admin_etiquetas_path
    assert_nil empresas(:principal).reload.clave_costo
  end

  test "la clave del costo solo la cambia el admin" do
    %i[cajero bodeguero supervisor].each do |rol|
      iniciar_sesion(usuarios(rol))
      patch admin_etiquetas_path, params: { empresa: { clave_costo: "MURCIELAGO" } }
      assert_response :forbidden, rol
    end
    assert_nil empresas(:principal).reload.clave_costo
  end
end
