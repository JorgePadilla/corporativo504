require "test_helper"
require Rails.root.join("lib/middleware/dominio_canonico").to_s

# corporativo504.com y www.corporativo504.com llegan al mismo servidor y se redirigen a la app (solo en producción).
class DominioCanonicoTest < ActiveSupport::TestCase
  setup do
    app = ->(_env) { [ 200, { "content-type" => "text/plain" }, [ "app" ] ] }
    @pila = Rack::MockRequest.new(Middleware::DominioCanonico.new(app, host: "app.corporativo504.com"))
  end

  test "la raíz y www van a la app con el mismo camino" do
    %w[corporativo504.com www.corporativo504.com].each do |host|
      respuesta = @pila.get("https://#{host}/inventario/productos?q=llanta")
      assert_equal 301, respuesta.status, host
      assert_equal "https://app.corporativo504.com/inventario/productos?q=llanta", respuesta.location
    end
  end

  test "la app y el chequeo de salud pasan" do
    assert_equal "app", @pila.get("https://app.corporativo504.com/sesion/new").body
    assert_equal 200, @pila.get("http://corporativo504.com/up").status
  end

  test "el destino es siempre el host fijo" do
    respuesta = @pila.get("https://otro.example/x", "HTTP_HOST" => "otro.example", "HTTP_X_FORWARDED_HOST" => "malo.example")
    assert_equal "https://app.corporativo504.com/x", respuesta.location
  end

  test "está en la pila de producción" do
    produccion = File.read(Rails.root.join("config/environments/production.rb"))
    assert_match "config.middleware.insert_before 0, Middleware::DominioCanonico", produccion
  end
end
