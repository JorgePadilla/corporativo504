require "test_helper"

# Escoger caja (pos_root): las consultas no crecen con la cantidad de cajas (sin N+1 de sesiones_caja).
class PosConsultasTest < ActionDispatch::IntegrationTest
  def consultas_de(path)
    consultas = []
    cuenta = lambda do |*, payload|
      consultas << payload[:sql] unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) || payload[:cached]
    end
    ActiveSupport::Notifications.subscribed(cuenta, "sql.active_record") { get path }
    assert_response :success
    consultas
  end

  test "escoger caja: las consultas no crecen con la cantidad de cajas abiertas" do
    iniciar_sesion(usuarios(:cajero))
    pocas = consultas_de(pos_root_path)

    con_tenant(empresas(:principal)) do
      6.times do |i|
        caja = Caja.create!(tienda: tiendas(:centro), bodega: bodegas(:centro), nombre: "Caja extra #{i}",
                            punto_emision: format("%03d", 10 + i))
        SesionCaja.create!(caja: caja, usuario: usuarios(:admin))
      end
    end
    muchas = consultas_de(pos_root_path)

    repetidas = muchas.tally.select { |_sql, veces| veces > 1 }.keys
    assert_equal pocas.size, muchas.size,
                 "con 6 cajas más hubo #{muchas.size - pocas.size} consultas más; repetidas: #{repetidas.join(" | ")}"
    assert_select "#cajas article", 8
    assert_select "#cajas a", text: "Vender", count: 1 # solo su caja: las otras están en el turno del admin
    assert_select "#cajas p", text: "En uso por otro cajero.", count: 6
  end
end
