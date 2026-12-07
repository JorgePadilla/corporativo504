require "test_helper"

# RecetaItemPolicy: la receta la editan admin y bodeguero (gestionar_productos) con el módulo inventario.
class ServiciosRecetaItemPolicyTest < ActiveSupport::TestCase
  def politica(membresia) = RecetaItemPolicy.new(membresia, RecetaItem)

  test "admin y bodeguero editan recetas; supervisor y cajero no" do
    con_tenant(empresas(:principal)) do
      assert_predicate politica(membresias(:admin)), :update?
      assert_predicate politica(membresias(:bodeguero)), :edit?
      refute_predicate politica(membresias(:supervisor)), :update?
      refute_predicate politica(membresias(:cajero)), :update?
      refute_predicate politica(membresias(:cajero)), :edit?
      refute_predicate politica(nil), :update?
    end
  end

  test "sin el módulo inventario en sus tiendas, nadie edita recetas" do
    con_tenant(empresas(:principal)) do
      Tienda.find_each { |tienda| tienda.update_columns(modulos: tienda.modulos.merge("inventario" => false)) }
      refute_predicate politica(membresias(:admin).reload), :update?
    end
  end
end
