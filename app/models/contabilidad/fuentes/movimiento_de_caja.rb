# Entrada o salida de efectivo de un turno sin documento (MovimientoCaja con motivo libre): contra "efectivo por
# clasificar", para que el contador la reclasifique con una partida manual. Las que nacen de otro documento no van aquí:
# la contabiliza ese documento con la sesión del turno (la reposición de caja chica, el depósito al banco...).
module Contabilidad
  module Fuentes
    class MovimientoDeCaja < Base
      # [modelo, columna]: documentos que dejan su propio movimiento de caja y lo contabilizan ellos mismos.
      LIGADOS = [ [ "MovimientoCajaChica", :movimiento_caja_id ], [ "MovimientoBancario", :movimiento_caja_id ],
                  [ "PagoProveedor", :movimiento_caja_id ], [ "AbonoCliente", :movimiento_caja_id ] ].freeze

      def evento = "registro"

      def alcance
        LIGADOS.reduce(::MovimientoCaja.includes(sesion_caja: :caja)) do |relacion, (modelo, columna)|
          relacion.where.not(id: modelo.constantize.where.not(columna => nil).select(columna))
        end
      end

      def asiento(movimiento)
        monto = movimiento.tipo_entrada? ? movimiento.monto_centavos : -movimiento.monto_centavos
        { fecha: fecha_de(movimiento.created_at), tienda: movimiento.sesion_caja.caja.tienda, sesion_caja: movimiento.sesion_caja,
          concepto: "#{movimiento.tipo_entrada? ? "Entrada" : "Salida"} de caja: #{movimiento.motivo}".truncate(400),
          lineas: [ { cuenta: :caja, debe: monto }, { cuenta: :efectivo_por_clasificar, haber: monto } ] }
      end
    end
  end
end
