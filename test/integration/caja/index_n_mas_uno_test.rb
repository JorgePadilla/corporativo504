require "test_helper"

# QA caja: en /caja la política y ruta_venta leen turno.caja; el controlador les da la caja ya cargada, así que
# no sale un SELECT de caja por cada turno abierto.
class CajaIndexNMasUnoTest < ActionDispatch::IntegrationTest
  test "la lista de cajas no hace una consulta de caja por turno abierto" do
    con_tenant(empresas(:principal)) do
      SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:supervisor), fondo_inicial_centavos: 0)
      SesionCaja.abrir!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 0)
    end
    iniciar_sesion(usuarios(:admin))

    consultas = []
    contar = ->(*, payload) { consultas << payload[:sql] }
    ActiveSupport::Notifications.subscribed(contar, "sql.active_record") { get caja_root_path }
    assert_response :success

    por_id = consultas.grep(/FROM "cajas" WHERE "cajas"."empresa_id" = \? AND "cajas"."id" = \?/)
    assert_empty por_id, "#{por_id.size} consultas de caja por id (una por turno abierto)"
    assert_select "#cajas article", minimum: 3
  end
end
