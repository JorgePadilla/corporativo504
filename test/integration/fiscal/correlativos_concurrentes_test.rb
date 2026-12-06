require "test_helper"

# Criterio "CAI: 50 ventas simultáneas en 3 cajas → Los correlativos son únicos y consecutivos, sin huecos".
# Corre solo con bin/qa --final. Cada hilo usa su propia conexión (las transacciones de la prueba no se ven entre
# conexiones, por eso no es transaccional) y cada venta corre en su transacción, como el cobro de pos.
# Al terminar, el teardown de Rails invalida las fixtures: la siguiente prueba las vuelve a cargar y borra lo de aquí.
class FiscalCorrelativosConcurrentesTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  VENTAS = 50
  HILOS = 6

  test "50 ventas simultáneas en 3 cajas: correlativos únicos y consecutivos, sin huecos" do
    solo_qa_final! :concurrencia

    empresa = empresas(:principal)
    sesiones = con_tenant(empresa) do
      # caja_norte solo tiene un CAI vencido: se le registra uno vigente.
      CaiRango.create!(caja: cajas(:caja_norte), cai: "9C072C-8BAF47-5C3D9E-6A1B8C-7D4E0F-3A", tipo_documento: "01",
                       rango_inicial: 1, rango_final: 1_000, fecha_limite: Date.current + 100)
      [ sesiones_caja(:abierta),
        SesionCaja.create!(caja: cajas(:caja2), usuario: usuarios(:supervisor)),
        SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin)) ]
    end
    trabajos = Queue.new
    VENTAS.times { |i| trabajos << sesiones[i % sesiones.size] }
    trabajos.close

    ActiveRecord::Base.connection_pool.release_connection # el hilo principal no retiene una conexión
    salida = Queue.new
    errores = Queue.new
    arranque = Queue.new
    hilos = HILOS.times.map do
      Thread.new do
        arranque.pop # todos arrancan a la vez
        while (sesion = trabajos.pop)
          ActiveRecord::Base.connection_pool.with_connection do
            ActsAsTenant.with_tenant(empresa) do
              Factura.transaction do
                factura = Facturacion::Emision.new(sesion_caja: sesion, usuario: sesion.usuario)
                                              .emitir!(tipo: :factura, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
                salida << [ sesion.caja_id, factura.numero ]
              end
            end
          end
        end
      rescue StandardError => error
        errores << error
      end
    end
    HILOS.times { arranque << true }
    hilos.each(&:join)

    assert errores.empty?, "Fallaron ventas: #{Array.new(errores.size) { errores.pop.full_message(highlight: false) }.join("\n")}"
    numeros = Array.new(salida.size) { salida.pop }
    assert_equal VENTAS, numeros.size

    por_caja = numeros.group_by(&:first).transform_values { |pares| pares.map(&:last).sort }
    con_tenant(empresa) do
      sesiones.each do |sesion|
        caja = sesion.caja
        esperados = (1..por_caja.fetch(caja.id).size).map { |n| format("%s-%08d", caja.identificador, n) }
        assert_equal esperados, por_caja.fetch(caja.id), "#{caja.nombre}: correlativos únicos y consecutivos, sin huecos"
        assert_equal esperados, Factura.where(sesion_caja: sesion).order(:numero).pluck(:numero), "#{caja.nombre}: en la base"
        assert_equal esperados.size, SerieDocumento.ultimo_numero(caja, :factura), "#{caja.nombre}: la serie"
      end
      assert_equal VENTAS, Factura.count
      assert_equal VENTAS, FacturaItem.count
    end
  end
end
