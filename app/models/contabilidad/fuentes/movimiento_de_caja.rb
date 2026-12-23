# Entrada o salida de efectivo de un turno sin documento (MovimientoCaja con motivo libre): contra "efectivo por
# clasificar", para que el contador la reclasifique con una partida manual. La salida que repone la caja chica no va
# aquí: la contabiliza el movimiento de caja chica (Fuentes::MovimientoDeCajaChica) con la sesión del turno.
module Contabilidad
  module Fuentes
    class MovimientoDeCaja < Base
      def evento = "registro"
      def alcance = ::MovimientoCaja.where.not(id: ::MovimientoCajaChica.where.not(movimiento_caja_id: nil).select(:movimiento_caja_id))
                                    .includes(sesion_caja: :caja)

      def asiento(movimiento)
        monto = movimiento.tipo_entrada? ? movimiento.monto_centavos : -movimiento.monto_centavos
        { fecha: fecha_de(movimiento.created_at), tienda: movimiento.sesion_caja.caja.tienda, sesion_caja: movimiento.sesion_caja,
          concepto: "#{movimiento.tipo_entrada? ? "Entrada" : "Salida"} de caja: #{movimiento.motivo}".truncate(400),
          lineas: [ { cuenta: :caja, debe: monto }, { cuenta: :efectivo_por_clasificar, haber: monto } ] }
      end
    end
  end
end
