require "test_helper"

# La devolución a consumidor final sin RTN está bloqueada (docs/DECISIONES.md), también si la nota se emite
# a otro cliente con RTN: la nota va al mismo adquirente (RTN) de la factura.
class FiscalNotaCreditoConsumidorFinalTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @cajero = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
    @supervisor = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:supervisor))
    @cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Cliente RTN", rtn: "08019000000003") }
  end

  def arroz = [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ]

  def nota!(factura, cliente: @cliente)
    @supervisor.emitir!(tipo: :nota_credito, cliente: cliente, referencia: factura, motivo: "Devolución", lineas: arroz)
  end

  def serie_06 = con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :nota_credito) }

  test "una factura a consumidor final no admite nota de crédito a un RTN cualquiera" do
    factura = @cajero.emitir!(lineas: arroz) # CONSUMIDOR FINAL
    error = assert_raises(Facturacion::Error) { nota!(factura) }
    assert_equal "La factura #{factura.numero} se emitió a consumidor final sin RTN: la devolución está bloqueada. " \
                 "Si la factura tiene un error, anúlela.", error.message
    assert_equal 0, serie_06
  end

  test "tampoco si la factura a consumidor final llevó nombre e identidad" do
    factura = @cajero.emitir!(lineas: arroz, cliente_identidad: { nombre: "María López", numero: "0801199012345" })
    assert_match "consumidor final sin RTN", assert_raises(Facturacion::Error) { nota!(factura) }.message
    assert_equal 0, serie_06
  end

  test "el RTN de la nota es el de la factura" do
    factura = @cajero.emitir!(cliente: @cliente, lineas: arroz)
    otro = con_tenant(@empresa) { Cliente.create!(nombre: "Otro, S.A.", rtn: "08019000000002") }
    error = assert_raises(Facturacion::Error) { nota!(factura, cliente: otro) }
    assert_equal "El cliente de la nota de crédito (RTN 08019000000002) no es el de la factura #{factura.numero} " \
                 "(RTN 08019000000003).", error.message

    nota = nota!(factura)
    assert_equal "08019000000003", nota.cliente_rtn
    assert_equal 1, serie_06
  end
end
