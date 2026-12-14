require "test_helper"

# Pos::VentaPolicy#demo?: la impresión del ticket demo de entrenamiento exige poder vender en la caja (show?) y
# que la tienda de la caja tenga el módulo demo activo (lo activa la consola plataforma).
class Pos::VentaPolicyTest < ActiveSupport::TestCase
  setup do
    @caja = cajas(:caja1) # tienda centro, empresa principal; turno abierto de la cajera
    @modulos_centro = tiendas(:centro).modulos
  end

  teardown do
    # Los cambios de modulos quedan en la transacción del test, pero se restauran por si el entorno no fuera
    # transaccional: ninguna otra prueba debe ver el módulo demo activo sin pedirlo.
    sin_tenant { tiendas(:centro).update_columns(modulos: @modulos_centro) }
  end

  def con_demo(activo)
    con_tenant(empresas(:principal)) do
      tiendas(:centro).update!(modulos: { "demo" => activo })
      # La política cachea record.tienda: al cambiar el módulo hay que recargar la caja.
      @caja.reload
    end
  end

  def con_demo_ausente
    con_tenant(empresas(:principal)) do
      tiendas(:centro).update!(modulos: { "inventario" => true, "reportes" => true })
      @caja.reload
    end
  end

  test "demo? exige vender en la caja y el módulo demo de su tienda" do
    # La política consulta el turno abierto de la caja, así que se evalúa dentro del tenant.
    con_demo(true)
    con_tenant(empresas(:principal)) do
      assert Pos::VentaPolicy.new(membresias(:admin), @caja).demo?
      # El cajero dueño del turno abierto de la caja también puede practicar.
      assert Pos::VentaPolicy.new(membresias(:cajero), @caja).demo?

      # El bodeguero no vende, aunque la tienda tenga el módulo.
      assert_not Pos::VentaPolicy.new(membresias(:bodeguero), @caja).demo?
    end

    # Llave demo ausente: apagado (solo la consola plataforma lo enciende).
    con_demo_ausente
    con_tenant(empresas(:principal)) do
      assert_not Pos::VentaPolicy.new(membresias(:admin), @caja).demo?
    end

    con_demo(false)
    con_tenant(empresas(:principal)) do
      assert_not Pos::VentaPolicy.new(membresias(:admin), @caja).demo?
      assert_not Pos::VentaPolicy.new(membresias(:cajero), @caja).demo?
    end
  end
end
