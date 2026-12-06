require "test_helper"

# Devolución completa en notas parciales: cada nota calcula base = total ÷ (1 + tasa) con su propio redondeo. Desde
# invoicehn 0.4 la nota que devuelve lo último de una tarifa toma la base y el ISV que quedan, así que el neto del periodo
# (Reportes::Cierre, resumen Art. 38) queda en cero por tarifa para una venta devuelta entera.
class QaNotaCreditoPorTarifaTest < ActiveSupport::TestCase
  test "tres unidades al 15 % y al 18 % devueltas de una en una: el neto por tarifa queda en cero" do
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
end
