require "test_helper"
require Rails.root.join("db/migrate/20261223000028_create_libro_mayor")
require Rails.root.join("db/migrate/20261223000029_contabilidad_automatica")

# Barridos simultáneos (el job y el botón "Contabilizar ahora" a la vez) no duplican partidas ni movimientos del kardex:
# origen + evento es único en partidas y cada movimiento se liga una sola vez (partidas_kardex). Corre solo con
# bin/qa --final. Cada hilo usa su propia conexión (no es transaccional): al final se borra lo de contabilidad, quitando
# un momento los triggers que impiden borrar partidas contabilizadas (las demás tablas las limpian las fixtures).
class Contabilidad::BarridoConcurrenteTest < ActiveSupport::TestCase
  include ServiciosPruebasHelper

  self.use_transactional_tests = false

  VENTAS = 24
  HILOS = 4

  teardown do
    conexion = ActiveRecord::Base.connection
    triggers = CreateLibroMayor::TRIGGERS.merge(ContabilidadAutomatica::TRIGGERS)
    triggers.each_key { |nombre| conexion.execute("DROP TRIGGER IF EXISTS #{nombre}") }
    sin_tenant do
      [ PartidaKardex, PartidaLinea, Partida, ErrorContabilizacion, CuentaEnlace, CategoriaGasto, PeriodoContable ].each(&:delete_all)
      CuentaContable.update_all(padre_id: nil)
      CuentaContable.delete_all
      MovimientoInventario.delete_all
    end
  ensure
    triggers&.each_value { |sql| conexion.execute(sql) }
  end

  test "cuatro barridos a la vez: una partida por factura y cada movimiento del kardex ligado una vez" do
    solo_qa_final! :concurrencia

    empresa = empresas(:principal)
    activar_contabilidad!(empresa)
    entrada!(productos(:arroz), 100_000)
    cobro = Ventas::Cobrar.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
    facturas = Array.new(VENTAS) { cobro.cobrar!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000, descuento_centavos: 0 } ], forma: :efectivo).factura }

    ActiveRecord::Base.connection_pool.release_connection
    errores = Queue.new
    arranque = Queue.new
    hilos = HILOS.times.map do
      Thread.new do
        arranque.pop
        ActiveRecord::Base.connection_pool.with_connection { Contabilidad::Barrido.run!(empresa) }
      rescue StandardError => error
        errores << error
      end
    end
    HILOS.times { arranque << true }
    hilos.each(&:join)

    assert errores.empty?, "Fallaron barridos: #{Array.new(errores.size) { errores.pop.full_message(highlight: false) }.join("\n")}"
    con_tenant(empresa) do
      assert_empty ErrorContabilizacion.abiertos.pluck(:mensaje)
      assert_equal facturas.map(&:id).sort, Partida.where(origen_type: "Factura", evento: "emision").pluck(:origen_id).sort
      assert_equal MovimientoInventario.count, PartidaKardex.count
      assert_equal PartidaKardex.count, PartidaKardex.distinct.count(:movimiento_inventario_id)
      assert_equal 0, Contabilidad::Barrido.run!(empresa).contabilizadas
    end
  end
end
