require "test_helper"

# Ventas::LimiteDescuento: la fórmula del límite de descuento por ganancia (docs/DECISIONES.md, 22 de diciembre de 2026).
class PosLimiteDescuentoTest < ActiveSupport::TestCase
  Articulo = Data.define(:nombre, :precio_centavos, :tipo_isv)

  def linea(precio:, isv: "g15", costo:, cantidad: 1_000, descuento: 0, porcentaje: 50)
    Ventas::LimiteDescuento.new(porcentaje: porcentaje)
                           .linea(producto: Articulo.new("Llanta", precio, isv), cantidad_milesimas: cantidad,
                                  descuento_centavos: descuento, costo_unit_centavos: costo)
  end

  test "ISV 15: la ganancia es sin ISV y el límite vuelve a lempiras con ISV" do
    l = linea(precio: 18_000, costo: 10_000) # base 15_652.17 → 15_652
    assert_equal 18_000, l.valor
    assert_equal 5_652, l.ganancia
    assert_equal 3_249, l.libre, "⌊5_652 × 50 × 115 / 10_000⌋ = ⌊3_249.9⌋"
    assert_equal 17_900, l.maximo, "deja L 1.00 de la unidad"
  end

  test "en el límite exacto no pide autorización; un centavo más sí" do
    refute_predicate linea(precio: 18_000, costo: 10_000, descuento: 3_249), :requiere_autorizacion?
    assert_predicate linea(precio: 18_000, costo: 10_000, descuento: 3_250), :requiere_autorizacion?
    refute_predicate linea(precio: 18_000, costo: 10_000, descuento: 0), :requiere_autorizacion?
  end

  test "ISV 18" do
    l = linea(precio: 3_000, isv: "g18", costo: 2_200) # base 2_542.37 → 2_542
    assert_equal 342, l.ganancia
    assert_equal 201, l.libre # ⌊342 × 50 × 118 / 10_000⌋
  end

  test "exento y cantidad fraccionada: sin ISV; el piso es L 1.00 por unidad, proporcional" do
    l = linea(precio: 2_800, isv: "exento", costo: 2_000, cantidad: 1_500) # 1.5 lb
    assert_equal 4_200, l.valor
    assert_equal 1_200, l.ganancia
    assert_equal 600, l.libre
    assert_equal 4_200 - 150, l.maximo
    assert_equal 25, linea(precio: 16_800, isv: "exento", costo: 0, cantidad: 250).then { |x| x.valor - x.maximo }, "¼ de unidad: L 0.25"
    assert_equal 1, linea(precio: 2_800, isv: "exento", costo: 0, cantidad: 1).then { |x| x.valor - x.maximo }, "el piso se redondea hacia arriba"
  end

  test "costo 0: toda la base es ganancia; al 100 % se puede descontar todo menos el piso" do
    l = linea(precio: 11_500, costo: 0, porcentaje: 100)
    assert_equal 10_000, l.ganancia
    assert_equal 11_500, l.libre
    assert_predicate linea(precio: 11_500, costo: 0, porcentaje: 100, descuento: 11_450), :bajo_piso?
  end

  test "costo sobre el precio: el límite libre es 0 y cualquier descuento pide autorización" do
    l = linea(precio: 1_150, costo: 2_000, descuento: 1)
    assert_operator l.ganancia, :<, 0
    assert_equal 0, l.libre
    assert_predicate l, :requiere_autorizacion?
    refute_predicate linea(precio: 1_150, costo: 2_000), :requiere_autorizacion?
  end

  test "0 %: todo descuento pide autorización; nil: regla apagada" do
    assert_equal 0, linea(precio: 18_000, costo: 10_000, porcentaje: 0).libre
    refute_predicate Ventas::LimiteDescuento.new(porcentaje: nil), :activo?
    assert_predicate Ventas::LimiteDescuento.new(porcentaje: 0), :activo?
  end

  test "porcentaje fuera de 0..100 es un error de programación" do
    assert_raises(ArgumentError) { Ventas::LimiteDescuento.new(porcentaje: 101) }
    assert_raises(ArgumentError) { Ventas::LimiteDescuento.new(porcentaje: "50") }
  end
end
