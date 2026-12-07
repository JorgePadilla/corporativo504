require "test_helper"

# Órdenes de consumo: solo admin y bodeguero (registrar_consumo) y solo con el módulo inventario.
class ConsumoOrdenConsumoPolicyTest < ActiveSupport::TestCase
  def politica(membresia, registro = OrdenConsumo) = OrdenConsumoPolicy.new(membresia, registro)
  def movimientos(membresia) = MovimientoInventarioPolicy.new(membresia, MovimientoInventario)

  test "admin y bodeguero pueden; cajero y supervisor no" do
    { admin: true, bodeguero: true, cajero: false, supervisor: false }.each do |rol, puede|
      membresia = membresias(rol)
      assert_equal puede, movimientos(membresia).consumo?, "#{rol}: consumo?"
      assert_equal puede, politica(membresia).index?, "#{rol}: index?"
      assert_equal puede, politica(membresia).show?, "#{rol}: show?"
      assert_equal puede, politica(membresia).create?, "#{rol}: create?"
    end
    refute politica(nil).index?, "sin membresía"
  end

  test "un plan sin inventario tampoco, aunque el rol sea admin" do
    membresia = membresias(:cajero_segunda)
    membresia.update!(rol: "admin")
    refute tiendas(:segunda).modulo?(:inventario)
    refute movimientos(membresia).consumo?
    refute politica(membresia).index?
    refute politica(membresia).show?
  end

  test "el Scope deja solo las órdenes de las bodegas que la membresía ve" do
    con_tenant(empresas(:principal)) do
      centro = OrdenConsumo.create!(bodega: bodegas(:centro), numero: 1, nota: "Centro")
      norte = OrdenConsumo.create!(bodega: bodegas(:norte), numero: 2, nota: "Norte")

      assert_equal [ centro, norte ].sort_by(&:id), OrdenConsumoPolicy::Scope.new(membresias(:admin), OrdenConsumo).resolve.order(:id).to_a
      membresia = membresias(:bodeguero)
      membresia.update!(tienda: tiendas(:centro))
      assert_equal [ centro ], OrdenConsumoPolicy::Scope.new(membresia, OrdenConsumo).resolve.to_a
      assert_empty OrdenConsumoPolicy::Scope.new(nil, OrdenConsumo).resolve
    end
  end
end
