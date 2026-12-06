require "test_helper"

# Hallazgo de QA: la lista de rangos CAI llamaba policy(rango).update? por fila y CaiRangoPolicy#update? hacía
# record.facturas.none?: una consulta a facturas por cada rango.
class Admin::QaCaiIndexNMasUnoTest < ActionDispatch::IntegrationTest
  def consultas_a_facturas
    consultas = []
    contar = ->(*, payload) { consultas << payload[:sql] if payload[:name] != "SCHEMA" && payload[:sql].include?("\"facturas\"") }
    ActiveSupport::Notifications.subscribed(contar, "sql.active_record") { get admin_cai_rangos_path }
    assert_response :success
    consultas.size
  end

  test "la lista de rangos CAI no hace una consulta a facturas por rango" do
    iniciar_sesion(usuarios(:admin))
    antes = consultas_a_facturas
    con_tenant(empresas(:principal)) do
      20.times do |i|
        CaiRango.create!(caja: cajas(:caja1), cai: "35A1C6-2B4F81-9C7D3E-0A5B2C-1D8E4F-7A", tipo_documento: "factura",
                         rango_inicial: 10_000 + i * 100, rango_final: 10_099 + i * 100, fecha_limite: Date.current + 100)
      end
    end
    despues = consultas_a_facturas
    assert_equal antes, despues, "consultas a facturas: #{antes} con 4 rangos, #{despues} con 24"
  end

  test "el enlace Editar sigue oculto para un rango con documentos emitidos" do
    iniciar_sesion(usuarios(:admin))
    crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ])
    rango = cai_rangos(:caja1_factura)

    get admin_cai_rangos_path
    assert_response :success
    assert_select "a[href=?]", edit_admin_cai_rango_path(rango), count: 0
    assert_select "a[href=?]", edit_admin_cai_rango_path(cai_rangos(:caja2_factura)), count: 1
  end
end
