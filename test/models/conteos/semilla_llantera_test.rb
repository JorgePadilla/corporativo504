require "test_helper"

# El demo de la llantera trae un conteo semanal aplicado: un solo ajuste (faltó un juego de tapones) y no se repite al
# correr la semilla otra vez.
class ConteoSemillaLlanteraTest < ActiveSupport::TestCase
  test "un conteo aplicado con un faltante de tapones, una sola vez" do
    2.times { capture_io { load Rails.root.join("db/seeds/llantera.rb") } }

    con_tenant(Empresa.find_by!(rtn: "05019026000031")) do
      conteo = ConteoInventario.sole
      assert conteo.estado_aplicado?
      ajustes = MovimientoInventario.tipo_ajuste.where(referencia: conteo.referencia)
      assert_equal [ [ "ACTAPON", -1_000 ] ], ajustes.joins(:producto).pluck("productos.codigo", :cantidad_milesimas)
      assert_equal 38_000, Existencia.find_by!(producto: Producto.find_by!(codigo: "ACTAPON")).cantidad_milesimas
      assert Inventario::Conteo::Diferencias.new(conteo).filas.size >= 20
    end
  end
end
