require "test_helper"

# Una nota de crédito es una devolución parcial (o total) de su factura (docs/PLAN.md): no devuelve más de lo
# facturado por producto ni en total, ni productos que no estaban, contando las notas ya emitidas. Una nota
# rechazada no deja documento ni consume número de la serie 06.
class FiscalNotaCreditoLimitesTest < ActiveSupport::TestCase
  setup do
    @empresa = empresas(:principal)
    @cajero = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:cajero))
    @supervisor = Facturacion::Emision.new(sesion_caja: sesiones_caja(:abierta), usuario: usuarios(:supervisor))
    @cliente = con_tenant(@empresa) { Cliente.create!(nombre: "Cliente RTN", rtn: "08019000000003") }
  end

  def arroz(cantidad = 1_000, **extra) = { producto: productos(:arroz), cantidad_milesimas: cantidad, **extra }

  def factura!(lineas) = @cajero.emitir!(cliente: @cliente, lineas: lineas)

  def nota!(referencia, lineas)
    @supervisor.emitir!(tipo: :nota_credito, cliente: @cliente, referencia: referencia, motivo: "Devolución", lineas: lineas)
  end

  def notas_emitidas = con_tenant(@empresa) { [ Factura.nota_credito.count, SerieDocumento.ultimo_numero(cajas(:caja1), :nota_credito) ] }

  def rechazada!(referencia, lineas)
    antes = notas_emitidas
    error = assert_raises(Facturacion::Error) { nota!(referencia, lineas) }
    assert_equal antes, notas_emitidas, "ni nota ni número 06 consumido"
    error
  end

  test "no devuelve más cantidad de la facturada" do
    factura = factura!([ arroz(1_000) ]) # L 21.50
    error = rechazada!(factura, [ arroz(50_000) ])
    assert_equal "De Arroz Progreso 1 lb quedan 1 UND por devolver de la factura #{factura.numero}; la nota pide 50 UND.",
                 error.message
  end

  test "no devuelve un producto que no está en la factura" do
    factura = factura!([ arroz(1_000) ])
    error = rechazada!(factura, [ { producto: productos(:cerveza), cantidad_milesimas: 1_000 } ])
    assert_equal "#{productos(:cerveza).nombre} no está en la factura #{factura.numero}.", error.message
  end

  test "varias notas no suman más que la factura" do
    factura = factura!([ arroz(1_000) ])
    nota!(factura, [ arroz(1_000) ]) # devuelve todo
    error = rechazada!(factura, [ arroz(1_000) ])
    assert_match "quedan 0", error.message
  end

  test "dos líneas del mismo producto en una nota cuentan juntas" do
    factura = factura!([ arroz(2_000) ])
    rechazada!(factura, [ arroz(1_000), arroz(1_500) ])
    assert_equal 2_150 * 2, nota!(factura, [ arroz(1_000), arroz(1_000) ]).total_centavos
  end

  test "devoluciones parciales hasta completar la factura" do
    factura = factura!([ arroz(3_000), { producto: productos(:frijol), cantidad_milesimas: 1_500 } ]) # 64.50 + 42.00
    assert_equal 2_150, nota!(factura, [ arroz(1_000) ]).total_centavos
    assert_equal 4_200 + 2_150, nota!(factura, [ { producto: productos(:frijol), cantidad_milesimas: 1_500 }, arroz(1_000) ]).total_centavos
    assert_equal 2_150, nota!(factura, [ arroz(1_000) ]).total_centavos
    rechazada!(factura, [ arroz(1) ])
    assert_equal factura.total_centavos, con_tenant(@empresa) { factura.notas_credito_emitidas.sum(:total_centavos) }
  end

  test "una nota anulada libera lo que había devuelto" do
    factura = factura!([ arroz(1_000) ])
    nota = nota!(factura, [ arroz(1_000) ])
    con_tenant(@empresa) { nota.update!(estado: :anulada, anulada_at: Time.current, motivo_anulacion: "Error") }
    assert_equal 2_150, nota!(factura, [ arroz(1_000) ]).total_centavos
  end

  test "sin precio, la nota usa el precio facturado aunque el catálogo haya cambiado" do
    factura = factura!([ arroz(2_000) ]) # L 21.50 c/u
    con_tenant(@empresa) { productos(:arroz).update!(precio_centavos: 9_900) }
    nota = nota!(factura, [ arroz(1_000) ])
    assert_equal 2_150, nota.total_centavos
    con_tenant(@empresa) { assert_equal [ 2_150 ], nota.items.pluck(:precio_unit_centavos) }
  end

  test "con un precio mayor al facturado el total pasa de la factura y se rechaza" do
    factura = factura!([ arroz(1_000) ])
    error = rechazada!(factura, [ arroz(1_000, precio_unit_centavos: 10_000) ])
    assert_equal "No se pudo emitir la nota de crédito: la nota acredita L 100.00 de Gravado 15% y de la factura " \
                 "#{factura.numero} queda L 21.50 por acreditar", error.message
  end

  test "el descuento de la factura se reparte entre las devoluciones" do
    factura = factura!([ arroz(3_000, descuento_centavos: 100) ]) # 64.50 - 1.00 = 63.50
    assert_equal 6_350, factura.total_centavos
    # Proporcional y acumulado, como Facturacion::NotaCredito::Linea#descuento_para (hallazgo de QA: con ceil sin
    # acumular, varias notas parciales devolvían más descuento del facturado).
    primera = nota!(factura, [ arroz(1_000) ]) # 21.50 - round(100/3) = 21.17
    assert_equal 2_117, primera.total_centavos
    segunda = nota!(factura, [ arroz(2_000) ]) # el resto: 43.00 - (100 - 33) = 42.33
    assert_equal 4_233, segunda.total_centavos
    assert_equal factura.total_centavos, primera.total_centavos + segunda.total_centavos
  end

  test "dentro de la transacción del llamador: el rechazo no estorba lo demás" do
    factura = factura!([ arroz(1_000) ])
    Factura.transaction do
      rechazada!(factura, [ arroz(5_000) ])
      nota!(factura, [ arroz(1_000) ])
    end
    assert_equal [ 1, 1 ], notas_emitidas
  end
end
