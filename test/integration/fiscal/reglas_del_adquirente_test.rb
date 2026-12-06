require "test_helper"

# Reglas del adquirente que la emisión hace cumplir (docs/PLAN.md y docs/DECISIONES.md):
# - Venta a consumidor final de más de L 10,000: nombre y documento de identidad (Art. 11 num. 2).
# - Nota de crédito a consumidor final sin RTN: bloqueada con aviso (Art. 26 num. 1-2; decisión del 5/12/2026).
class FiscalReglasDelAdquirenteTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @emision = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
  end

  def cervezas(cantidad) = [ { producto: productos(:cerveza), cantidad_milesimas: cantidad * 1_000 } ] # L 30.00 c/u

  def serie = con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :factura) }

  test "más de L 10,000 a consumidor final sin identidad: bloqueada con el aviso" do
    error = assert_raises(Facturacion::Error) { @emision.emitir!(tipo: :factura, lineas: cervezas(334)) } # L 10,020.00
    assert_equal "La venta pasa de L 10,000.00 a consumidor final: ingrese el nombre y el número de identidad del cliente.",
                 error.message
    assert_equal 0, serie, "no se consume número"
    assert_equal 0, sin_tenant { Factura.count }
  end

  test "el número de identidad sin nombre no basta" do
    assert_raises(Facturacion::Error) do
      @emision.emitir!(tipo: :factura, lineas: cervezas(334), cliente_identidad: "0801199012345")
    end
  end

  test "con nombre e identidad se emite y la factura los guarda" do
    factura = @emision.emitir!(tipo: :factura, lineas: cervezas(334),
                               cliente_identidad: { nombre: "María López", numero: "0801199012345" })

    assert_equal 1_002_000, factura.total_centavos
    assert_equal "María López", factura.cliente_nombre
    assert_equal "0801199012345", factura.cliente_identidad
    assert_nil factura.cliente_rtn
    assert_equal "DNI 0801199012345", factura.documento_fiscal.customer.identification_line
  end

  test "un Cliente sin RTN con su identidad también sirve" do
    cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Juan Pérez") }
    factura = @emision.emitir!(tipo: :factura, lineas: cervezas(334), cliente: cliente, cliente_identidad: "0801198500001")

    assert_equal "Juan Pérez", factura.cliente_nombre
    assert_equal "0801198500001", factura.cliente_identidad
    assert_equal cliente.id, factura.cliente_id
  end

  test "exactamente L 10,000 o con RTN no pide identidad" do
    assert_equal 1_000_000, @emision.emitir!(tipo: :factura, lineas: cervezas(333) + [ { producto: productos(:arroz), cantidad_milesimas: 1_000, precio_unit_centavos: 1_000 } ]).total_centavos
    cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Empresa, S.A.", rtn: "08019000000004") }
    assert_equal 1_002_000, @emision.emitir!(tipo: :factura, lineas: cervezas(334), cliente: cliente).total_centavos
  end

  test "nota de crédito a consumidor final sin RTN: bloqueada con el aviso" do
    factura = @emision.emitir!(tipo: :factura, lineas: cervezas(2))
    sin_rtn = con_tenant(@empresa) { Cliente.create!(nombre: "Juan Pérez") }
    supervisor = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:supervisor))

    [ nil, sin_rtn ].each do |cliente|
      error = assert_raises(Facturacion::Error) do
        supervisor.emitir!(tipo: :nota_credito, lineas: cervezas(1), cliente: cliente, referencia: factura, motivo: "Devolución")
      end
      assert_equal "Una nota de crédito necesita el nombre y el RTN del cliente: a consumidor final sin RTN no se puede " \
                   "emitir. Si la factura tiene un error, anúlela.", error.message
    end
    assert_equal 0, con_tenant(@empresa) { SerieDocumento.ultimo_numero(cajas(:caja1), :nota_credito) }
    assert_equal 1, sin_tenant { Factura.count }
  end
end
