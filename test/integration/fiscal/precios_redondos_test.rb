require "test_helper"

# Criterio "ISV: Carrito con precios redondos (L 10.00, L 11.00, L 21.50) → El total de la factura es igual a la
# suma de los precios de góndola". Con precios sin ISV, L 10.00 salía L 10.01; con prices_include_isv: true no.
class FiscalPreciosRedondosTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @emision = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
    @diez, @once = con_tenant(@empresa) do
      [ Producto.create!(codigo: "REDONDO-10", nombre: "Jabón de baño", precio_centavos: 1_000, tipo_isv: :g15),
        Producto.create!(codigo: "REDONDO-11", nombre: "Cerveza Imperial lata", precio_centavos: 1_100, tipo_isv: :g18) ]
    end
  end

  def linea(producto, cantidad = 1_000) = { producto: producto, cantidad_milesimas: cantidad }

  test "L 10.00 + L 11.00 + L 21.50 = L 42.50" do
    factura = @emision.emitir!(tipo: :factura, lineas: [ linea(@diez), linea(@once), linea(productos(:arroz)) ])

    assert_equal 4_250, factura.total_centavos
    assert_equal "42.50", factura.documento_fiscal.total.to_fixed
    con_tenant(@empresa) { assert_equal [ 1_000, 1_100, 2_150 ], factura.items.order(:id).pluck(:total_centavos) }
  end

  test "cada precio redondo solo, y repetido, cobra exactamente el precio de góndola" do
    [ @diez, @once, productos(:arroz), productos(:cerveza), productos(:frijol) ].each do |producto|
      [ 1_000, 3_000, 7_000 ].each do |cantidad|
        factura = @emision.emitir!(tipo: :factura, lineas: [ linea(producto, cantidad) ])
        assert_equal producto.precio_centavos * cantidad / 1_000, factura.total_centavos, "#{producto.nombre} × #{cantidad / 1_000}"
      end
    end
  end
end
