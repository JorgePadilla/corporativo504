require "test_helper"

# ProveedorPolicy: gestionar_proveedores (admin y bodeguero) crea y edita; el listado también con registrar_compras;
# todo con el módulo inventario.
class ProveedorPolicyTest < ActiveSupport::TestCase
  setup do
    @proveedor = con_tenant(empresas(:principal)) { Proveedor.create!(codigo: "PR01", nombre: "Distribuidora de Llantas del Norte") }
  end

  test "admin y bodeguero listan, crean y editan" do
    %i[admin bodeguero].each do |rol|
      politica = ProveedorPolicy.new(membresias(rol), Proveedor)
      assert politica.index?, rol
      assert politica.create?, rol
      assert ProveedorPolicy.new(membresias(rol), @proveedor).update?, rol
      assert_equal [ @proveedor.id ], con_tenant(empresas(:principal)) { ProveedorPolicy::Scope.new(membresias(rol), Proveedor).resolve.ids }
    end
  end

  test "cajero y supervisor no pueden" do
    %i[cajero supervisor].each do |rol|
      assert_not ProveedorPolicy.new(membresias(rol), Proveedor).index?, rol
      assert_not ProveedorPolicy.new(membresias(rol), Proveedor).create?, rol
      assert_not ProveedorPolicy.new(membresias(rol), @proveedor).update?, rol
    end
  end

  test "sin membresía no hay alcance, y un plan sin el módulo inventario no puede" do
    assert_empty con_tenant(empresas(:principal)) { ProveedorPolicy::Scope.new(nil, Proveedor).resolve.to_a }
    membresia = membresias(:cajero_segunda)
    membresia.update!(rol: "bodeguero")
    assert_not ProveedorPolicy.new(membresia, Proveedor).index?
    assert_not ProveedorPolicy.new(membresia, Proveedor).create?
  end
end
