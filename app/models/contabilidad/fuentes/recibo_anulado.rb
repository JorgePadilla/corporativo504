# Recibo anulado (solo uno pendiente se anula): el espejo de su emisión; la mercadería vuelve (kardex `anulacion` con
# la referencia del recibo).
module Contabilidad
  module Fuentes
    class ReciboAnulado < ReciboEmitido
      def evento = "anulacion"
      def alcance = ::Recibo.estado_anulado
      def columna_fecha = :anulado_at

      def asiento(recibo)
        kardex = kardex_de_referencia(recibo.referencia, %w[anulacion])
        { fecha: fecha_de(recibo.anulado_at), tienda: recibo.tienda, kardex: kardex,
          sesion_caja: sesion_al_momento(recibo.sesion_caja, recibo.anulado_at),
          concepto: "Anulación del recibo #{recibo.referencia}",
          lineas: invertir(lineas_del_recibo(recibo)) + lineas_de_inventario(kardex, contra: :costo_ventas) }
      end
    end
  end
end
