require "test_helper"

# En producción (show_exceptions = :all) un registro inexistente o un error inesperado muestran las páginas
# de public/. Deben estar en español y con la ilustración de Flowbite (docs/DECISIONES.md, CLAUDE.md).
class QaProductoPaginasDeErrorTest < ActionDispatch::IntegrationTest
  setup do
    @antes = Rails.application.env_config["action_dispatch.show_exceptions"]
    Rails.application.env_config["action_dispatch.show_exceptions"] = :all
  end

  teardown { Rails.application.env_config["action_dispatch.show_exceptions"] = @antes }

  test "la página 404 de un registro inexistente está en español y con ilustración" do
    iniciar_sesion(usuarios(:admin))
    get fiscal_factura_path(id: 999_999_999)

    assert_response :not_found
    assert_no_match(/doesn't exist|you were looking for|lang="en"/, response.body)
    assert_match(/<html lang="es"/, response.body)
    assert_match(/no existe|no se encontr/i, response.body)
  end

  %w[404 422 500 400].each do |codigo|
    test "public/#{codigo}.html está en español" do
      html = Rails.root.join("public/#{codigo}.html").read
      assert_match(/<html lang="es"/, html, "public/#{codigo}.html sigue con lang=\"en\"")
      assert_no_match(/We're sorry|doesn't exist|was rejected|cannot process|If you are the application owner/, html)
    end
  end
end
