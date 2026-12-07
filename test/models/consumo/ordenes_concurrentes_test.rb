require "test_helper"

# Órdenes de consumo creadas a la vez no repiten número: el número se calcula dentro de la transacción (BEGIN
# IMMEDIATE en SQLite) y el índice único (empresa_id, numero) es la red de seguridad con un reintento.
# Corre solo con bin/qa --final. Cada hilo usa su propia conexión (no es transaccional, como
# test/integration/fiscal/correlativos_concurrentes_test.rb). ordenes_consumo no tiene archivo de fixtures: lo que
# crea esta prueba se borra al final para que la siguiente empiece en 1.
class ConsumoOrdenesConcurrentesTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  ORDENES = 24
  HILOS = 6

  teardown do
    sin_tenant do
      MovimientoInventario.where.not(orden_consumo_id: nil).delete_all
      OrdenConsumo.delete_all
    end
  end

  test "órdenes simultáneas: números únicos y consecutivos, sin huecos, y todas sus líneas" do
    solo_qa_final! :concurrencia

    empresa = empresas(:principal)
    bodega = bodegas(:centro)
    usuario = usuarios(:bodeguero)
    trabajos = Queue.new
    ORDENES.times { |i| trabajos << i }
    trabajos.close

    ActiveRecord::Base.connection_pool.release_connection # el hilo principal no retiene una conexión
    salida = Queue.new
    errores = Queue.new
    arranque = Queue.new
    hilos = HILOS.times.map do
      Thread.new do
        arranque.pop # todos arrancan a la vez
        while (i = trabajos.pop)
          ActiveRecord::Base.connection_pool.with_connection do
            ActsAsTenant.with_tenant(empresa) do
              registro = OrdenConsumo.registrar!(bodega: bodega, usuario: usuario, nota: "Orden #{i}",
                                                 lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 },
                                                           { producto: productos(:frijol), cantidad_milesimas: 500 } ])
              salida << registro.orden.numero
            end
          end
        end
      rescue StandardError => error
        errores << error
      end
    end
    HILOS.times { arranque << true }
    hilos.each(&:join)

    assert errores.empty?, "Fallaron órdenes: #{Array.new(errores.size) { errores.pop.full_message(highlight: false) }.join("\n")}"
    numeros = Array.new(salida.size) { salida.pop }.sort
    assert_equal (1..ORDENES).to_a, numeros
    con_tenant(empresa) do
      assert_equal (1..ORDENES).to_a, OrdenConsumo.order(:numero).pluck(:numero)
      assert_equal ORDENES * 2, MovimientoInventario.tipo_consumo.where.not(orden_consumo_id: nil).count
      assert OrdenConsumo.includes(:movimientos).all? { |orden| orden.movimientos.size == 2 }
      assert_equal(-ORDENES * 1_000, Existencia.where(bodega: bodega, producto: productos(:arroz)).pick(:cantidad_milesimas))
    end
  end
end
