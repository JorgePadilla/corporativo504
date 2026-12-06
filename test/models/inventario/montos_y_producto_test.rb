require "test_helper"

class Inventario::MontosYProductoTest < ActiveSupport::TestCase
  include InventarioPruebasHelper

  test "Montos.centavos lee lempiras sin Float" do
    {
      "85.50" => 8_550, "85.5" => 8_550, "85" => 8_500, "0" => 0, ".5" => 50, "L 1,234.56" => 123_456,
      "L1234" => 123_400, " 12.30 " => 1_230, "1,000,000" => 100_000_000
    }.each do |texto, centavos|
      assert_equal centavos, Inventario::Montos.centavos(texto), texto
    end
  end

  test "Montos.centavos rechaza lo ambiguo o con más de 2 decimales" do
    [ "", "  ", "1,5", "12,34", "1.234", "-5", "+5", "abc", "1 000", "1,2,3", "L" ].each do |texto|
      assert_raises(ArgumentError, texto) { Inventario::Montos.centavos(texto) }
    end
  end

  test "Montos.texto para el valor del campo" do
    assert_equal "21.50", Inventario::Montos.texto(2_150)
    assert_equal "0.05", Inventario::Montos.texto(5)
    assert_equal "", Inventario::Montos.texto(nil)
    assert_raises(TypeError) { Inventario::Montos.texto(21.5) }
  end

  test "las reglas del formulario de productos solo corren en el contexto :inventario" do
    con_tenant(empresas(:principal)) do
      producto = Producto.new(codigo: "X-1", nombre: "Otro", unidad: "KG", precio_centavos: 100, stock_minimo_milesimas: -1)
      assert producto.valid?, "fuera del formulario (seeds, otros frentes) no cambia lo que acepta el modelo"
      refute producto.valid?(:inventario)
      assert_includes producto.errors.attribute_names, :unidad
      assert_includes producto.errors.attribute_names, :stock_minimo_milesimas
    end
  end

  test "precio_lempiras y stock_minimo convierten a centavos y milésimas" do
    con_tenant(empresas(:principal)) do
      producto = Producto.new(codigo: "X-2", nombre: "Otro", unidad: "LB", precio_lempiras: "28.75", stock_minimo: "1.25")
      assert_equal [ 2_875, 1_250 ], [ producto.precio_centavos, producto.stock_minimo_milesimas ]
      assert producto.save(context: :inventario)

      producto.precio_lempiras = "28,75"
      refute producto.valid?(:inventario)
      assert_equal 2_875, producto.precio_centavos, "un texto mal escrito no cambia el precio guardado"
      assert_equal "28,75", producto.precio_lempiras
    end
  end

  test "bajo_minimo_en cuenta como 0 los productos sin existencia y usa <= como Existencia#bajo_minimo?" do
    kardex!(bodegas(:centro), productos(:arroz), :compra, 10_000, costo_unit_centavos: 1_700) # = mínimo
    kardex!(bodegas(:centro), productos(:frijol), :compra, 20_001, costo_unit_centavos: 2_000) # > mínimo

    con_tenant(empresas(:principal)) do
      bajos = Producto.bajo_minimo_en(Bodega.where(id: bodegas(:centro).id))
      assert_equal %w[arroz cerveza], bajos.order(:nombre).map { |p| p.nombre.split.first.downcase }
      assert Existencia.find_by!(bodega: bodegas(:centro), producto: productos(:arroz)).bajo_minimo?
      assert_equal :bajo_minimo, Existencia.find_by!(bodega: bodegas(:centro), producto: productos(:arroz)).estado
    end
  end

  test "Existencia::Stock.estado" do
    assert_equal :agotado, Existencia::Stock.estado(0, 0)
    assert_equal :agotado, Existencia::Stock.estado(-500, 1_000)
    assert_equal :bajo_minimo, Existencia::Stock.estado(1_000, 1_000)
    assert_equal :disponible, Existencia::Stock.estado(1_001, 1_000)
    assert_equal :agotado, Existencia::Stock.estado(nil, 0)
  end

  test "valor_en redondea medio centavo hacia arriba" do
    kardex!(bodegas(:centro), productos(:frijol), :compra, 1_250, costo_unit_centavos: 2_002) # 1.25 × 20.02 = 25.025
    con_tenant(empresas(:principal)) do
      assert_equal 2_503, Producto.valor_en(Bodega.where(id: bodegas(:centro).id))
    end
  end

  # Un traslado cuya entrada falla (p. ej. un error de la base) no deja la salida sola.
  class TrasladoQueFallaEnLaEntrada < Inventario::Traslado
    def self.model_name = Inventario::Traslado.model_name

    private
      def kardex!(**opciones)
        raise ActiveRecord::RecordInvalid, MovimientoInventario.new if opciones[:tipo] == :traslado_entrada

        super
      end
  end

  test "un traslado que falla en la entrada deshace también la salida" do
    kardex!(bodegas(:centro), productos(:arroz), :compra, 5_000, costo_unit_centavos: 1_700)
    con_tenant(empresas(:principal)) do
      traslado = TrasladoQueFallaEnLaEntrada.new(bodegas: Bodega.all, usuario: usuarios(:bodeguero), producto_id: productos(:arroz).id,
                                                 bodega_origen_id: bodegas(:centro).id, bodega_destino_id: bodegas(:norte).id,
                                                 cantidad: "2")

      refute traslado.guardar
      assert_predicate traslado.errors[:base], :any?
      assert_equal 5_000, Existencia.find_by!(bodega: bodegas(:centro), producto: productos(:arroz)).cantidad_milesimas
      assert_equal [ "compra" ], MovimientoInventario.pluck(:tipo)
    end
  end
end
