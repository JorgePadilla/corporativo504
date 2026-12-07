require "test_helper"

# CompraPolicy: registrar_compras (admin y bodeguero) + módulo inventario + bodega que la membresía puede ver.
class ComprasCompraPolicyTest < ActiveSupport::TestCase
  include InventarioPruebasHelper

  setup do
    @centro = crear_compra(bodegas(:centro))
    @norte = crear_compra(bodegas(:norte))
  end

  test "admin y bodeguero pueden registrar, listar, ver y abrir la foto" do
    %i[admin bodeguero].each do |rol|
      politica = CompraPolicy.new(membresias(rol), Compra)
      assert politica.index?, rol
      assert politica.create?, rol
      [ @centro, @norte ].each do |compra|
        assert puede?(membresias(rol), compra, :show?), "#{rol} show"
        assert puede?(membresias(rol), compra, :foto?), "#{rol} foto"
      end
      assert_equal [ @centro.id, @norte.id ].sort, alcance(membresias(rol)).sort
    end
  end

  test "cajero y supervisor no pueden" do
    %i[cajero supervisor].each do |rol|
      politica = CompraPolicy.new(membresias(rol), Compra)
      assert_not politica.index?, rol
      assert_not politica.create?, rol
      assert_not puede?(membresias(rol), @centro, :show?), rol
      assert_not puede?(membresias(rol), @centro, :foto?), rol
    end
  end

  test "un plan sin el módulo inventario no puede, aunque el rol tenga el permiso" do
    membresia = membresias(:cajero_segunda)
    membresia.update!(rol: "bodeguero")
    assert_not tiendas(:segunda).modulo?(:inventario)
    assert_not CompraPolicy.new(membresia, Compra).index?
    assert_not CompraPolicy.new(membresia, Compra).create?

    # Y en la principal, si sus tiendas pierden el módulo
    [ tiendas(:centro), tiendas(:norte) ].each { |tienda| tienda.update!(modulos: tienda.modulos.merge("inventario" => false)) }
    bodeguero = Membresia.find(membresias(:bodeguero).id)
    assert_not CompraPolicy.new(bodeguero, Compra).index?
    assert_not puede?(bodeguero, @centro, :show?)
    assert_empty alcance(bodeguero)
  end

  test "un bodeguero limitado a una tienda solo ve las compras de las bodegas de esa tienda" do
    membresia = membresias(:bodeguero)
    membresia.update!(tienda: tiendas(:centro))
    membresia = Membresia.find(membresia.id)

    assert puede?(membresia, @centro, :show?)
    assert_not puede?(membresia, @norte, :show?)
    assert_not puede?(membresia, @norte, :foto?)
    assert_equal [ @centro.id ], alcance(membresia)
  end

  test "sin membresía no puede nada" do
    assert_not CompraPolicy.new(nil, Compra).index?
    assert_not puede?(nil, @centro, :show?)
  end

  private
    def crear_compra(bodega)
      con_tenant(bodega.empresa) { Compra.create!(bodega: bodega, usuario: usuarios(:bodeguero), proveedor: "Dental Depot") }
    end

    # Las políticas corren con la empresa fijada (como en el controlador).
    def puede?(membresia, compra, accion) = con_tenant(compra.empresa) { CompraPolicy.new(membresia, compra).public_send(accion) }

    def alcance(membresia)
      con_tenant(membresia.empresa) { CompraPolicy::Scope.new(membresia, Compra).resolve.pluck(:id) }
    end
end
