require "test_helper"

class SeguridadConfiguracionProduccionTest < ActiveSupport::TestCase
  test "producción fuerza SSL y los correos usan el dominio real" do
    contenido = Rails.root.join("config/environments/production.rb").read
    assert_match(/^\s*config\.assume_ssl = true/, contenido)
    assert_match(/^\s*config\.force_ssl = true/, contenido)
    assert_no_match(/default_url_options = \{ host: "example\.com" \}/, contenido)
  end
end
