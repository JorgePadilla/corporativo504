require "test_helper"

class Inventario::KardexTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @bodega = bodegas(:centro)
    @arroz = productos(:arroz)
  end

  def registrar!(**opciones)
    Inventario::Kardex.registrar!(bodega: @bodega, producto: @arroz, referencia: "PRUEBA", usuario: usuarios(:bodeguero),
                                  **opciones)
  end

  test "una compra crea el movimiento y la existencia en la misma operación" do
    con_tenant(@empresa) do
      resultado = registrar!(tipo: :compra, cantidad_milesimas: 10_000, costo_unit_centavos: 1_800, proveedor: "Distribuidora X")

      assert_predicate resultado.movimiento, :persisted?
      assert_equal "compra", resultado.movimiento.tipo
      assert_equal "Distribuidora X", resultado.movimiento.proveedor
      assert_equal 10_000, resultado.existencia.cantidad_milesimas
      refute_predicate resultado, :stock_negativo?
    end
  end

  test "existencias = suma del kardex por bodega" do
    con_tenant(@empresa) do
      registrar!(tipo: :compra, cantidad_milesimas: 10_000, costo_unit_centavos: 1_700)
      registrar!(tipo: :venta, cantidad_milesimas: -1_500)
      registrar!(tipo: :ajuste, cantidad_milesimas: -500, nota: "Bolsa rota")
      registrar!(tipo: :traslado_salida, cantidad_milesimas: -2_000)
      Inventario::Kardex.registrar!(bodega: bodegas(:norte), producto: @arroz, tipo: :traslado_entrada,
                                    cantidad_milesimas: 2_000, referencia: "T-1", usuario: nil)
      registrar!(tipo: :devolucion, cantidad_milesimas: 1_000)
      registrar!(tipo: :anulacion, cantidad_milesimas: 1_500)

      [ bodegas(:centro), bodegas(:norte) ].each do |bodega|
        kardex = MovimientoInventario.where(bodega: bodega, producto: @arroz).sum(:cantidad_milesimas)
        assert_equal kardex, Existencia.find_by!(bodega: bodega, producto: @arroz).cantidad_milesimas
      end
      assert_equal 8_500, Existencia.find_by!(bodega: @bodega, producto: @arroz).cantidad_milesimas
    end
  end

  test "la venta sin stock se permite y avisa con stock_negativo?" do
    con_tenant(@empresa) do
      resultado = registrar!(tipo: :venta, cantidad_milesimas: -3_000)

      assert_predicate resultado, :stock_negativo?
      assert_equal(-3_000, resultado.existencia.cantidad_milesimas)
    end
  end

  test "el signo se valida por tipo" do
    con_tenant(@empresa) do
      assert_raises(ActiveRecord::RecordInvalid) { registrar!(tipo: :venta, cantidad_milesimas: 1_000) }
      assert_raises(ActiveRecord::RecordInvalid) { registrar!(tipo: :compra, cantidad_milesimas: -1_000, costo_unit_centavos: 1) }
      assert_raises(ActiveRecord::RecordInvalid) { registrar!(tipo: :ajuste, cantidad_milesimas: 0) }
      assert_raises(ActiveRecord::RecordInvalid) { registrar!(tipo: :regalo, cantidad_milesimas: 1_000) }
      assert_equal 0, MovimientoInventario.count
      assert_equal 0, Existencia.count, "un movimiento inválido no deja existencia"
    end
  end

  test "costo promedio ponderado en compras" do
    con_tenant(@empresa) do
      registrar!(tipo: :compra, cantidad_milesimas: 10_000, costo_unit_centavos: 1_000) # sin stock: toma el costo
      assert_equal 1_000, @arroz.reload.costo_centavos

      # 10 a L 10.00 + 5 a L 13.01 = (10000 + 6505) / 15 = 1100.33 → 1100
      registrar!(tipo: :compra, cantidad_milesimas: 5_000, costo_unit_centavos: 1_301)
      assert_equal 1_100, @arroz.reload.costo_centavos

      # Otra bodega cuenta: el promedio es por producto en toda la empresa.
      Inventario::Kardex.registrar!(bodega: bodegas(:norte), producto: @arroz, tipo: :compra, cantidad_milesimas: 15_000,
                                    costo_unit_centavos: 1_301, referencia: "C-3", usuario: nil)
      # (15 × 1100 + 15 × 1301) / 30 = 1200.5 → 1201 (medio hacia arriba)
      assert_equal 1_201, @arroz.reload.costo_centavos

      registrar!(tipo: :venta, cantidad_milesimas: -1_000)
      assert_equal 1_201, @arroz.reload.costo_centavos, "la venta no cambia el costo"
      assert_equal 1_201, MovimientoInventario.tipo_venta.last.costo_unit_centavos, "la venta registra el costo promedio"
    end
  end

  test "con stock negativo la compra toma su propio costo" do
    con_tenant(@empresa) do
      registrar!(tipo: :venta, cantidad_milesimas: -2_000)
      registrar!(tipo: :compra, cantidad_milesimas: 5_000, costo_unit_centavos: 1_950)

      assert_equal 1_950, @arroz.reload.costo_centavos
      assert_equal 3_000, Existencia.find_by!(bodega: @bodega, producto: @arroz).cantidad_milesimas
    end
  end

  test "rechaza bodega y producto de empresas distintas" do
    con_tenant(@empresa) do
      clavos = sin_tenant { productos(:clavos) }
      assert_raises(ArgumentError) do
        Inventario::Kardex.registrar!(bodega: @bodega, producto: clavos, tipo: :compra, cantidad_milesimas: 1_000,
                                      referencia: nil, usuario: nil, costo_unit_centavos: 1)
      end
    end
  end

  test "dentro de una transacción mayor, un error deshace movimiento y existencia" do
    con_tenant(@empresa) do
      assert_raises(RuntimeError) do
        ActiveRecord::Base.transaction do
          registrar!(tipo: :venta, cantidad_milesimas: -1_000)
          raise "falla la venta"
        end
      end
      assert_equal 0, MovimientoInventario.count
      assert_nil Existencia.find_by(bodega: @bodega, producto: @arroz)
    end
  end

  test "el kardex no se edita" do
    con_tenant(@empresa) do
      movimiento = registrar!(tipo: :compra, cantidad_milesimas: 1_000, costo_unit_centavos: 100).movimiento
      assert_raises(ActiveRecord::ReadOnlyRecord) { movimiento.update!(nota: "cambio") }
    end
  end

  # QA (riesgo): un llamador que rescata dentro de su transacción no puede dejar un movimiento sin su existencia.
  test "dentro de una transacción mayor que rescata el error, no queda un movimiento huérfano" do
    con_tenant(@empresa) do
      ActiveRecord::Base.transaction do
        con_existencia_rota do
          registrar!(tipo: :venta, cantidad_milesimas: -1_000)
        rescue ActiveRecord::RecordInvalid
          # el llamador muestra el error de la línea y sigue con las demás
        end
        registrar!(tipo: :compra, cantidad_milesimas: 2_000, costo_unit_centavos: 100) # la siguiente línea sí entra
      end

      kardex = MovimientoInventario.where(bodega: @bodega, producto: @arroz).sum(:cantidad_milesimas)
      existencia = Existencia.find_by(bodega: @bodega, producto: @arroz)&.cantidad_milesimas.to_i
      assert_equal 2_000, kardex
      assert_equal kardex, existencia, "existencias != suma del kardex (quedó un movimiento huérfano)"
    end
  end

  test "una bodega inactiva no recibe movimientos: BodegaInactiva (ArgumentError) con mensaje para el usuario" do
    con_tenant(@empresa) do
      @bodega.update!(activa: false)
      antes = [ MovimientoInventario.count, Existencia.count, @arroz.reload.costo_centavos ]

      %i[compra venta ajuste anulacion].each do |tipo|
        cantidad = tipo == :venta ? -1_000 : 1_000
        error = assert_raises(Inventario::Kardex::BodegaInactiva, tipo.to_s) do
          registrar!(tipo: tipo, cantidad_milesimas: cantidad, costo_unit_centavos: 1_000)
        end
        assert_kind_of ArgumentError, error
        assert_equal @bodega, error.bodega
        assert_equal "La bodega #{@bodega.nombre} está inactiva: no se le pueden registrar movimientos de inventario. " \
                     "Actívela o use otra bodega.", error.message
      end
      assert_equal antes, [ MovimientoInventario.count, Existencia.count, @arroz.reload.costo_centavos ]

      @bodega.update!(activa: true)
      assert_predicate registrar!(tipo: :compra, cantidad_milesimas: 1_000, costo_unit_centavos: 1_000).movimiento, :persisted?
    end
  end

  private
    def con_existencia_rota
      Existencia.define_singleton_method(:find_or_create_by!) { |*| raise ActiveRecord::RecordInvalid }
      yield
    ensure
      Existencia.singleton_class.send(:remove_method, :find_or_create_by!)
    end
end
