# Factura (01) anulada: el espejo de su emisión, con la fecha de la anulación. La mercadería que vuelve (kardex
# `anulacion` con el número de la factura) entra al inventario contra el costo de venta. Si salió de un recibo, solo se
# devuelve a "por facturar" (el recibo queda pendiente otra vez; el dinero y la mercadería siguen en el recibo).
#
# La anulación de una factura de un turno ya cerrado no se cuenta en ese turno (su cuadre guardado no cambia).
module Contabilidad
  module Fuentes
    class FacturaAnulada < VentaFacturada
      def evento = "anulacion"
      def alcance = ::Factura.factura.anulada
      def columna_fecha = :anulada_at

      def asiento(factura)
        recibo = recibo_de(factura)
        datos = { fecha: fecha_de(factura.anulada_at), tienda: factura.tienda,
                  concepto: "Anulación de la factura #{factura.numero}#{" (del recibo #{recibo.referencia})" if recibo}" }
        return datos.merge(sesion_caja: nil, lineas: invertir(lineas_de_recibo(factura, recibo))) if recibo

        kardex = kardex_de_referencia(factura.numero, %w[anulacion])
        datos.merge(sesion_caja: sesion_al_momento(factura.sesion_caja, factura.anulada_at), kardex: kardex,
                    lineas: lineas_de_pagos(factura.pagos.to_a, :haber, cliente: factura.cliente) +
                            lineas_de_venta(factura, :debe) +
                            lineas_de_inventario(kardex, contra: :costo_ventas))
      end
    end
  end
end
