# Factura (01) emitida: el cobro (caja, tarjetas por liquidar, banco o clientes según el pago) contra las ventas por
# tasa y el ISV por pagar; y el costo de lo vendido (kardex `venta` y el `consumo` de las recetas, con el número de la
# factura) contra el inventario de la tienda.
#
# Si la factura salió de un recibo (pagos.recibo_id): el dinero y la mercadería ya se contabilizaron con el recibo;
# aquí solo se reclasifica "ventas con recibo por facturar" y "ISV de recibos por facturar" a las ventas e ISV fiscales.
module Contabilidad
  module Fuentes
    class VentaFacturada < Base
      def evento = "emision"
      def alcance = ::Factura.factura

      def asiento(factura)
        recibo = recibo_de(factura)
        datos = { fecha: fecha_de(factura.created_at), tienda: factura.tienda, concepto: concepto(factura, recibo) }
        return datos.merge(sesion_caja: nil, lineas: lineas_de_recibo(factura, recibo)) if recibo

        kardex = kardex_de_referencia(factura.numero, %w[venta consumo])
        datos.merge(sesion_caja: factura.sesion_caja, kardex: kardex,
                    lineas: lineas_de_pagos(factura.pagos.to_a, :debe, cliente: factura.cliente) +
                            lineas_de_venta(factura, :haber) +
                            lineas_de_inventario(kardex, contra: :costo_ventas))
      end

      private
        def concepto(factura, recibo)
          ([ "Factura #{factura.numero}", factura.cliente_nombre ] + [ ("del recibo #{recibo.referencia}" if recibo) ]).compact.join(" · ")
        end

        def recibo_de(factura)
          id = factura.pagos.where.not(recibo_id: nil).pick(:recibo_id)
          ::Recibo.find(id) if id
        end

        # Ventas e ISV por facturar del recibo → ventas e ISV de la factura (mismas líneas y precios: la diferencia, si
        # la hubiera por redondeo, va a otros ingresos u otros gastos).
        def lineas_de_recibo(factura, recibo)
          diferencia = (base_de(factura) + isv_de(factura)) - (base_de(recibo) + isv_de(recibo))
          [ { cuenta: :ventas_por_facturar, debe: base_de(recibo) }, { cuenta: :isv_por_facturar, debe: isv_de(recibo) } ] +
            lineas_de_venta(factura, :haber) +
            [ diferencia.positive? ? { cuenta: :otros_gastos, debe: diferencia } : { cuenta: :otros_ingresos, haber: -diferencia } ]
        end
    end
  end
end
