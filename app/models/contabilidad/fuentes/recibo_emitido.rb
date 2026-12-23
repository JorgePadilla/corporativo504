# Recibo sin CAI emitido: el cobro (caja, tarjetas por liquidar o banco) contra "ventas con recibo por facturar" (la
# base) e "ISV de recibos por facturar"; y el costo de lo entregado (kardex con la referencia del recibo) contra el
# inventario. Cuando se factura (Fuentes::VentaFacturada) solo se reclasifica a las ventas e ISV fiscales, así las
# cuentas de ventas e ISV por pagar dan exacto lo del SAR.
module Contabilidad
  module Fuentes
    class ReciboEmitido < Base
      def evento = "emision"
      def alcance = ::Recibo.all

      def asiento(recibo)
        kardex = kardex_de_referencia(recibo.referencia, %w[venta consumo])
        { fecha: fecha_de(recibo.created_at), tienda: recibo.tienda, sesion_caja: recibo.sesion_caja, kardex: kardex,
          concepto: "Recibo #{recibo.referencia} · #{recibo.cliente_nombre}",
          lineas: lineas_del_recibo(recibo) + lineas_de_inventario(kardex, contra: :costo_ventas) }
      end

      private
        def lineas_del_recibo(recibo)
          [ { cuenta: MEDIOS.fetch(recibo.forma), debe: recibo.total_centavos },
            { cuenta: :ventas_por_facturar, haber: base_de(recibo) }, { cuenta: :isv_por_facturar, haber: isv_de(recibo) } ]
        end
    end
  end
end
