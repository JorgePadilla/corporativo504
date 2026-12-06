require "test_helper"

# Criterio "ISV: Venta con productos exentos, al 15 % y al 18 % → El desglose y el total cuadran al centavo con
# el cálculo manual". Precios con ISV incluido (Art. 7 de la Ley del ISV): por tarifa, total = suma de las líneas,
# base = total ÷ (1 + tasa) con el redondeo del Art. 9 (medio centavo hacia arriba), ISV = total − base.
class FiscalIsvDesgloseTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @emision = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
  end

  # El cálculo manual, en enteros: base = round_half_up(total × 100 / (100 + tasa)).
  def base_manual(total_centavos, tasa) = ((total_centavos * 100 * 2) + (100 + tasa)) / (2 * (100 + tasa))

  test "exento, 15 % y 18 % con descuento y cantidad fraccionaria cuadran al centavo" do
    factura = @emision.emitir!(tipo: :factura, lineas: [
      { producto: productos(:arroz), cantidad_milesimas: 2_000, descuento_centavos: 100 },  # g15: 2 × 21.50 − 1.00 = 42.00
      { producto: productos(:cerveza), cantidad_milesimas: 3_000 },                         # g18: 3 × 30.00 = 90.00
      { producto: productos(:frijol), cantidad_milesimas: 1_500 }                           # exento: 1.5 lb × 28.00 = 42.00
    ])

    # Cálculo manual (a mano, con calculadora):
    #   15 %: 42.00 ÷ 1.15 = 36.5217… → base 36.52, ISV 42.00 − 36.52 = 5.48
    #   18 %: 90.00 ÷ 1.18 = 76.2711… → base 76.27, ISV 90.00 − 76.27 = 13.73
    #   exento: 42.00
    #   total: 42.00 + 90.00 + 42.00 = 174.00
    #   descuento sin ISV: 43.00 ÷ 1.15 = 37.39 bruto − 36.52 base = 0.87
    assert_equal 3_652, base_manual(4_200, 15)
    assert_equal 7_627, base_manual(9_000, 18)

    assert_equal 4_200, factura.subtotal_exento_centavos
    assert_equal 0, factura.subtotal_exonerado_centavos
    assert_equal 3_652, factura.subtotal_g15_centavos
    assert_equal 548, factura.isv15_centavos
    assert_equal 7_627, factura.subtotal_g18_centavos
    assert_equal 1_373, factura.isv18_centavos
    assert_equal 87, factura.descuento_centavos
    assert_equal 17_400, factura.total_centavos
    assert_equal 1_921, factura.isv_centavos

    # Subtotal + ISV = total, y cada tarifa suma lo que pagan sus líneas.
    assert_equal factura.total_centavos,
                 factura.subtotal_exento_centavos + factura.subtotal_g15_centavos + factura.subtotal_g18_centavos +
                 factura.isv15_centavos + factura.isv18_centavos
    con_tenant(@empresa) do
      por_tasa = factura.items.group(:tipo_isv).sum(:total_centavos)
      assert_equal({ "g15" => 4_200, "g18" => 9_000, "exento" => 4_200 }, por_tasa)
      assert_equal por_tasa["g15"], factura.subtotal_g15_centavos + factura.isv15_centavos
      assert_equal por_tasa["g18"], factura.subtotal_g18_centavos + factura.isv18_centavos
    end

    # Lo guardado en columnas es lo mismo que imprime el documento de invoicehn.
    resumen = factura.documento_fiscal.summary
    assert_equal "36.52", resumen.bucket_for(:gravado_15).base.to_fixed
    assert_equal "5.48", resumen.bucket_for(:gravado_15).isv.to_fixed
    assert_equal "76.27", resumen.bucket_for(:gravado_18).base.to_fixed
    assert_equal "13.73", resumen.bucket_for(:gravado_18).isv.to_fixed
    assert_equal "42.00", resumen.bucket_for(:exento).base.to_fixed
    assert_equal "174.00", resumen.total.to_fixed
    assert_equal "CIENTO SETENTA Y CUATRO LEMPIRAS CON 00/100", factura.documento_fiscal.total_in_words
  end

  test "el ISV por tarifa coincide con el cálculo manual en un barrido de montos" do
    [ 1, 5, 99, 1_000, 1_150, 2_150, 3_333, 9_999, 12_345 ].each do |precio|
      { arroz: 15, cerveza: 18 }.each do |producto, tasa|
        factura = @emision.emitir!(tipo: :factura,
                                   lineas: [ { producto: productos(producto), cantidad_milesimas: 1_000, precio_unit_centavos: precio } ])
        base = base_manual(precio, tasa)
        subtotal, isv = tasa == 15 ? [ factura.subtotal_g15_centavos, factura.isv15_centavos ] : [ factura.subtotal_g18_centavos, factura.isv18_centavos ]

        assert_equal [ base, precio - base, precio ], [ subtotal, isv, factura.total_centavos ], "#{precio} centavos al #{tasa} %"
      end
    end
  end
end
