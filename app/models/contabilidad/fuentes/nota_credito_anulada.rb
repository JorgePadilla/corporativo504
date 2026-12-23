# Nota de crédito (06) anulada: el espejo de su emisión, con la fecha de la anulación. La mercadería que había vuelto
# sale otra vez (kardex `anulacion` negativo con el número de la nota).
module Contabilidad
  module Fuentes
    class NotaCreditoAnulada < NotaCreditoEmitida
      def evento = "anulacion"
      def alcance = ::Factura.nota_credito.anulada
      def columna_fecha = :anulada_at

      def asiento(nota)
        kardex = kardex_de_referencia(nota.numero, %w[anulacion])
        { fecha: fecha_de(nota.anulada_at), tienda: nota.tienda, kardex: kardex,
          sesion_caja: sesion_al_momento(nota.sesion_caja, nota.anulada_at),
          concepto: "Anulación de la nota de crédito #{nota.numero}",
          lineas: invertir(lineas_de_nota(nota)) + lineas_de_pagos(nota.pagos.to_a, :debe, cliente: nota.cliente) +
                  lineas_de_inventario(kardex, contra: :costo_ventas) }
      end
    end
  end
end
