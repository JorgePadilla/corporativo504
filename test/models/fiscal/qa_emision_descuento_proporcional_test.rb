require "test_helper"

# Facturacion::Emision#emitir!(tipo: :nota_credito) sin descuento_centavos: el descuento de cada nota parcial se
# redondea hacia arriba (ceildiv) sin descontar lo ya devuelto, y la nota que completa lo facturado toma
# max(descuento − ya devuelto, 0). Con varias parciales el descuento devuelto pasa del de la factura y al cliente le
# falta dinero al devolverlo todo. (Facturacion::NotaCredito siempre pasa descuento_centavos: solo afecta a quien
# llame a la firma congelada de la costura sin descuento.)
class QaEmisionDescuentoProporcionalTest < ActiveSupport::TestCase
  test "tres notas de 1 unidad sobre 3 unidades con L 0.01 de descuento devuelven el total de la factura" do
    empresa = empresas(:principal)
    sesion = sesiones_caja(:abierta)
    cliente = con_tenant(empresa) { Cliente.create!(nombre: "Distribuidora del Norte, S.A.", rtn: "05019005123499") }
    emision = Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:supervisor))
    factura = emision.emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 3_000, descuento_centavos: 1 } ],
                              cliente: cliente)
    assert_equal 6_449, factura.total_centavos

    notas = 3.times.map do |i|
      emision.emitir!(tipo: :nota_credito, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ],
                      cliente: cliente, referencia: factura, motivo: "Devolución #{i + 1}")
    end
    descuentos = con_tenant(empresa) { notas.sum { |nota| nota.items.sum(:descuento_centavos) } }
    assert_equal 1, descuentos, "el descuento devuelto pasa del de la factura"
    assert_equal factura.total_centavos, notas.sum(&:total_centavos)
  end
end
