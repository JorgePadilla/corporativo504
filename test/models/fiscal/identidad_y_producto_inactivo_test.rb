require "test_helper"

# Datos de la línea y del adquirente que la emisión valida antes de pedir número:
# - sobre L 10,000 a consumidor final, el documento de identidad es un DNI de 13 dígitos;
# - un producto inactivo no se factura (pero una nota sí lo devuelve).
class FiscalIdentidadYProductoInactivoTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @emision = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
  end

  def arroz(cantidad = 1_000) = [ { producto: productos(:arroz), cantidad_milesimas: cantidad } ]

  def serie = con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :factura) }

  test "sobre L 10,000 un número de identidad que no es un DNI no basta" do
    [ "abc", "0801", "08011990123456" ].each do |numero|
      error = assert_raises(Facturacion::Error) do
        @emision.emitir!(lineas: arroz(1_000_000), cliente_identidad: { nombre: "X", numero: numero })
      end
      assert_equal "El número de identidad (DNI) debe tener 13 dígitos, por ejemplo 0801-1990-12345.", error.message
    end
    assert_equal 0, serie
  end

  test "el DNI con guiones se acepta y se guarda con solo dígitos" do
    factura = @emision.emitir!(lineas: arroz(1_000_000), cliente_identidad: { nombre: "María López", numero: "0801-1990-12345" })
    assert_equal "0801199012345", factura.cliente_identidad
  end

  test "un producto inactivo no se factura" do
    con_tenant(@empresa) { productos(:arroz).update!(activo: false) }
    error = assert_raises(Facturacion::Error) { @emision.emitir!(lineas: arroz) }
    assert_equal "Arroz Progreso 1 lb está inactivo: no se puede facturar.", error.message
    assert_equal 0, serie
  end

  test "una nota de crédito sí devuelve un producto que se desactivó después de la venta" do
    cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Cliente RTN", rtn: "08019000000003") }
    factura = @emision.emitir!(cliente: cliente, lineas: arroz)
    con_tenant(@empresa) { productos(:arroz).update!(activo: false) }
    nota = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:supervisor))
                               .emitir!(tipo: :nota_credito, cliente: cliente, referencia: factura, motivo: "Devolución",
                                        lineas: arroz)
    assert_equal 2_150, nota.total_centavos
  end
end
