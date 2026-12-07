require "test_helper"

# Devolución completa de un producto pesado (LB) en varias notas de crédito parciales. Cada nota redondea su línea
# (cantidad × precio) al centavo por separado, y la factura la redondeó una sola vez. Desde invoicehn 0.4 cada línea de
# nota lleva un ajuste por redondeo (±2 centavos a lo más) y las notas suman exacto lo cobrado, hacia arriba y hacia
# abajo.
class QaNotaCreditoPesablesTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
    @cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    @queso = con_tenant(@empresa) do
      Producto.create!(codigo: "QUESO-LB", nombre: "Queso seco (libra)", unidad: "LB", precio_centavos: 3_333,
                       costo_centavos: 2_000, tipo_isv: "exento")
    end
  end

  def factura!(milesimas)
    Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                        .emitir!(lineas: [ { producto: @queso, cantidad_milesimas: milesimas } ], cliente: @cliente)
  end

  def devolver!(factura, milesimas, motivo)
    Facturacion::NotaCredito.new(factura: factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
                            .emitir!(cantidades: { "#{@queso.id}-3333" => milesimas }, motivo: motivo)
  end

  test "1.5 lb devueltas en tres notas de 0.5 lb: la tercera se emite y las notas suman la factura" do
    factura = factura!(1_500)            # 1.5 × 33.33 = 49.995 → L 50.00
    assert_equal 5_000, factura.total_centavos
    primera = devolver!(factura, 500, "Devolución 1") # 16.665 → L 16.67
    segunda = devolver!(factura, 500, "Devolución 2") # L 16.67; quedan L 16.66 y 0.5 lb

    tercera = devolver!(factura, 500, "Devolución 3")
    assert_equal factura.total_centavos, [ primera, segunda, tercera ].sum(&:total_centavos)
  end

  test "1.25 lb devueltas en cinco notas de 0.25 lb: se devuelve todo lo cobrado" do
    factura = factura!(1_250)            # 1.25 × 33.33 = 41.6625 → L 41.66
    notas = 5.times.map { |i| devolver!(factura, 250, "Devolución #{i + 1}") } # 8.3325 → L 8.33 cada una

    assert_predicate Facturacion::NotaCredito.new(factura: factura, usuario: usuarios(:supervisor)).lineas.first, :agotada?
    assert_equal factura.total_centavos, notas.sum(&:total_centavos), "al cliente le falta un centavo que ya no se puede devolver"
  end

  test "cada nota queda a lo más a dos centavos de su cantidad × precio" do
    factura = factura!(1_250)
    notas = 5.times.map { |i| devolver!(factura, 250, "Devolución #{i + 1}") }

    con_tenant(@empresa) do
      notas.each { |nota| assert_includes 832..834, nota.items.sole.total_centavos }
    end
    assert_equal factura.total_centavos, con_tenant(@empresa) { notas.sum { |nota| nota.items.sole.total_centavos } }
  end

  test "la última devolución de una línea con descuento vale exacto su saldo" do
    factura = Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                                  .emitir!(lineas: [ { producto: @queso, cantidad_milesimas: 1_500, descuento_centavos: 7 } ],
                                           cliente: @cliente) # 49.995 − 0.07 = 49.925 → L 49.93
    notas = 3.times.map { |i| devolver!(factura, 500, "Devolución #{i + 1}") }

    assert_equal factura.total_centavos, notas.sum(&:total_centavos)
    descuentos = con_tenant(@empresa) { notas.sum { |nota| nota.items.sum(:descuento_centavos) } }
    assert_operator descuentos, :>=, 7
  end
end
