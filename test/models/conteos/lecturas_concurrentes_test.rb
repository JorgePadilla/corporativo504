require "test_helper"

# Varias tabletas escanean el mismo conteo a la vez: ninguna lectura se pierde (el incremento es un UPDATE en SQL dentro
# de una transacción BEGIN IMMEDIATE, no lee-modifica-escribe). Corre solo con bin/qa --final. Cada hilo usa su propia
# conexión (no es transaccional, como test/models/consumo/ordenes_concurrentes_test.rb): lo que crea se borra al final.
class ConteoLecturasConcurrentesTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  LECTURAS = 60
  HILOS = 6

  teardown do
    sin_tenant do
      ConteoLinea.delete_all
      ConteoInventario.delete_all
    end
  end

  test "lecturas simultáneas del mismo producto suman todas" do
    solo_qa_final! :concurrencia

    empresa = empresas(:principal)
    conteo = ActsAsTenant.with_tenant(empresa) do
      ConteoInventario.create!(bodega: bodegas(:centro), iniciado_por: usuarios(:bodeguero))
    end
    trabajos = Queue.new
    LECTURAS.times { |i| trabajos << i }
    trabajos.close

    ActiveRecord::Base.connection_pool.release_connection
    errores = Queue.new
    arranque = Queue.new
    hilos = HILOS.times.map do
      Thread.new do
        arranque.pop
        while (i = trabajos.pop)
          ActiveRecord::Base.connection_pool.with_connection do
            ActsAsTenant.with_tenant(empresa) do
              codigo = i.even? ? "7421000000017" : "FRIJOL-LB"
              Inventario::Conteo::Lectura.new(conteo).sumar!(codigo: codigo, cantidad: (i.even? ? nil : "0.5"))
            end
          end
        end
      rescue StandardError => error
        errores << error
      end
    end
    HILOS.times { arranque << true }
    hilos.each(&:join)

    assert errores.empty?, "Fallaron lecturas: #{Array.new(errores.size) { errores.pop.full_message(highlight: false) }.join("\n")}"
    ActsAsTenant.with_tenant(empresa) do
      lineas = ConteoLinea.where(conteo_inventario_id: conteo.id).to_h { |l| [ l.producto_id, l.contado_milesimas ] }
      assert_equal({ productos(:arroz).id => LECTURAS / 2 * 1_000, productos(:frijol).id => LECTURAS / 2 * 500 }, lineas)
    end
  end
end
