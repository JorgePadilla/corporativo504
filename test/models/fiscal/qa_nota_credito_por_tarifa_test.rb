require "test_helper"

# Devolución completa en notas parciales: el total cuadra, pero base e ISV por tarifa no. Cada nota calcula
# base = total ÷ (1 + tasa) con su propio redondeo; la suma de las notas difiere en un centavo de la factura y el neto
# del periodo (Reportes::Cierre, resumen Art. 38) muestra gravado e ISV distintos de cero para una venta devuelta entera.
class QaNotaCreditoPorTarifaTest < ActiveSupport::TestCase
  test "tres unidades al 15 % y al 18 % devueltas de una en una: el neto por tarifa queda en cero" do
    skip "Pendiente en invoicehn (docs/DECISIONES.md): base e ISV de cada nota los calcula la gem a partir de su " \
         "total; la nota que agota una tarifa debería tomar lo que queda de la factura (p. ej. remaining: en " \
         "Issuance#issue_credit_note). Sobrescribirlos en la app haría que las columnas no coincidan con documento."
    empresa = empresas(:principal)
    sesion = sesiones_caja(:abierta)
    cliente = con_tenant(empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    factura = Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:cajero)).emitir!(
      lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 3_000 },
                { producto: productos(:arroz), cantidad_milesimas: 3_000 } ], cliente: cliente)
    claves = { "#{productos(:cerveza).id}-3000" => 1_000, "#{productos(:arroz).id}-2150" => 1_000 }
    notas = 3.times.map do |i|
      Facturacion::NotaCredito.new(factura: factura, sesion_caja: sesion, usuario: usuarios(:supervisor))
                              .emitir!(cantidades: claves, motivo: "Devolución #{i + 1}")
    end

    assert_equal factura.total_centavos, notas.sum(&:total_centavos) # esto sí cuadra
    neto = con_tenant(empresa) do
      Reportes::Cierre.new(periodo: "dia", fecha: Reportes::Periodo.hoy, tiendas: Tienda.all).neto
    end
    assert_equal({ gravado15: 0, isv15: 0, gravado18: 0, isv18: 0, total: 0 },
                 { gravado15: neto.gravado15, isv15: neto.isv15, gravado18: neto.gravado18, isv18: neto.isv18, total: neto.total })
  end

  # Lo aceptado mientras tanto: el total cuadra exacto y cada base e ISV por tarifa difiere a lo más un centavo.
  test "devolución completa en notas parciales: total exacto y a lo más un centavo por tarifa" do
    empresa = empresas(:principal)
    sesion = sesiones_caja(:abierta)
    cliente = con_tenant(empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    factura = Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:cajero)).emitir!(
      lineas: [ { producto: productos(:cerveza), cantidad_milesimas: 3_000 },
                { producto: productos(:arroz), cantidad_milesimas: 3_000 } ], cliente: cliente)
    claves = { "#{productos(:cerveza).id}-3000" => 1_000, "#{productos(:arroz).id}-2150" => 1_000 }
    3.times do |i|
      Facturacion::NotaCredito.new(factura: factura, sesion_caja: sesion, usuario: usuarios(:supervisor))
                              .emitir!(cantidades: claves, motivo: "Devolución #{i + 1}")
    end

    neto = con_tenant(empresa) do
      Reportes::Cierre.new(periodo: "dia", fecha: Reportes::Periodo.hoy, tiendas: Tienda.all).neto
    end
    assert_equal 0, neto.total
    [ neto.gravado15, neto.isv15, neto.gravado18, neto.isv18 ].each { |cifra| assert_includes(-1..1, cifra) }
  end
end
