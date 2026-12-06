require "test_helper"

# La nota de crédito acredita lo que la factura cobró (descripción, tarifa de ISV y costo de cada item),
# no lo que hoy dice el catálogo de productos (hallazgo de QA en el PR de fiscal).
class FiscalNotaCreditoDatosDeLaFacturaTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @sesion = sesiones_caja(:abierta)
    @cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    @factura = Facturacion::Emision.new(sesion_caja: @sesion, usuario: usuarios(:cajero))
                                   .emitir!(tipo: :factura, cliente: @cliente,
                                            lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2_000 } ])
  end

  def clave = "#{productos(:arroz).id}-#{productos(:arroz).precio_centavos}"

  def nota!(cantidad)
    Facturacion::NotaCredito.new(factura: @factura, sesion_caja: @sesion, usuario: usuarios(:supervisor))
                            .emitir!(cantidades: { clave => cantidad }, motivo: "Devolución")
  end

  test "la nota usa la tarifa de ISV, la descripción y el costo del item facturado aunque el producto cambie después" do
    original = con_tenant(@empresa) { @factura.items.sole }
    assert_equal "g15", original.tipo_isv
    assert_operator @factura.isv15_centavos, :>, 0

    # Después de la venta, inventario corrige el producto (pasa a exento, cambia el nombre y el costo).
    con_tenant(@empresa) do
      Producto.find(productos(:arroz).id).update!(tipo_isv: "exento", nombre: "Arroz Nuevo",
                                                  costo_centavos: original.costo_unit_centavos + 500)
    end

    nota = nota!(1_000)
    con_tenant(@empresa) do
      item = nota.items.sole
      assert_equal "g15", item.tipo_isv, "la nota debe acreditar el ISV al 15 % que cobró la factura"
      assert_equal original.descripcion, item.descripcion
      assert_equal original.costo_unit_centavos, item.costo_unit_centavos
      assert_operator nota.isv15_centavos, :>, 0
      assert_equal 0, nota.subtotal_exento_centavos
      # Lo acreditado es la mitad de lo facturado: misma base y mismo ISV, sin tomar nada del catálogo nuevo.
      assert_equal @factura.total_centavos / 2, nota.total_centavos
      # La mitad del ISV de la factura (± 1 centavo por el redondeo de invoicehn en cada documento).
      assert_operator (nota.isv15_centavos * 2 - @factura.isv15_centavos).abs, :<=, 2
    end
  end

  test "sin cambios en el catálogo la nota sale igual que antes (descripción y tarifa del producto)" do
    nota = nota!(2_000)
    con_tenant(@empresa) do
      item = nota.items.sole
      assert_equal productos(:arroz).nombre, item.descripcion
      assert_equal "g15", item.tipo_isv
      assert_equal @factura.total_centavos, nota.total_centavos
      assert_equal @factura.isv15_centavos, nota.isv15_centavos
    end
  end
end
