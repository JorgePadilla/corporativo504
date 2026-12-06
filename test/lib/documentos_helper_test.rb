# frozen_string_literal: true

require "test_helper"

# El constructor de documentos que usan caja, reportes y los demás frentes en sus pruebas.
class DocumentosHelperTest < ActiveSupport::TestCase
  test "factura con precios de góndola: total = suma de precios, vuelto y vista de cierre" do
    sesion = sesiones_caja(:abierta)
    factura = crear_documento!(
      sesion: sesion,
      lineas: [ { producto: productos(:arroz), cantidad_milesimas: 2000 },
                { producto: productos(:frijol), cantidad_milesimas: 1500 },
                { producto: productos(:cerveza), cantidad_milesimas: 1000, descuento_centavos: 500 } ],
      pagos: [ { forma: :efectivo, monto_centavos: :total, efectivo_recibido_centavos: 20_000 } ]
    )

    con_tenant(sesion.empresa) do
      # 2 × 21.50 + 1.5 × 28.00 + 30.00 − 5.00 = 110.00
      assert_equal 11_000, factura.total_centavos
      assert_equal factura.total_centavos, factura.items.sum(:total_centavos)
      assert_equal 9_000, factura.pagos.first.vuelto_centavos
      assert_equal "000-001-01-00000001", factura.numero
      assert_equal factura.total_centavos, Invoicehn::Invoice.from_h(factura.documento).total.amount * 100
      assert_equal 11_000, CierreSesion.find_by(sesion_id: sesion.id).efectivo
    end
  end

  test "nota de crédito con referencia y numeración propia" do
    sesion = sesiones_caja(:abierta)
    cliente = con_tenant(sesion.empresa) { Cliente.create!(nombre: "Distribuidora", rtn: "05019005123456") }
    factura = crear_documento!(sesion: sesion, cliente: cliente,
                               lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ])
    nota = crear_documento!(sesion: sesion, tipo: :nota_credito, referencia: factura, cliente: cliente,
                            lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ],
                            pagos: [ { forma: :efectivo, monto_centavos: :total } ])

    con_tenant(sesion.empresa) do
      assert nota.nota_credito?
      assert_equal "000-001-06-00000001", nota.numero
      assert_equal factura, nota.factura_referencia
      assert_equal 2_150, CierreSesion.find_by(sesion_id: sesion.id).devoluciones_efectivo
    end
  end
end
