# Nota de crédito (06) emitida: devoluciones sobre ventas (la base) y el ISV que ya no se debe, contra lo devuelto al
# cliente (caja, tarjeta, banco o clientes, según el pago de la nota). La mercadería que vuelve (kardex `devolucion` con
# el número de la nota) entra al inventario contra el costo de venta, al costo de la factura original.
module Contabilidad
  module Fuentes
    class NotaCreditoEmitida < Base
      def evento = "emision"
      def alcance = ::Factura.nota_credito

      def asiento(nota)
        kardex = kardex_de_referencia(nota.numero, %w[devolucion])
        { fecha: fecha_de(nota.created_at), tienda: nota.tienda, sesion_caja: nota.sesion_caja, kardex: kardex,
          concepto: "Nota de crédito #{nota.numero} · #{nota.cliente_nombre}",
          lineas: lineas_de_nota(nota) + lineas_de_pagos(nota.pagos.to_a, :haber, cliente: nota.cliente) +
                  lineas_de_inventario(kardex, contra: :costo_ventas) }
      end

      private
        def lineas_de_nota(nota)
          [ { cuenta: :devoluciones, debe: base_de(nota) }, { cuenta: :isv_15, debe: nota.isv15_centavos },
            { cuenta: :isv_18, debe: nota.isv18_centavos } ]
        end
    end
  end
end
