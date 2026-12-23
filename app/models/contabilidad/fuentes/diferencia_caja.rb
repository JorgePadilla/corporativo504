# Cierre de caja con diferencia: el faltante es un gasto contra la caja; el sobrante, un ingreso. Va con la sesión,
# así la caja del turno en libros = efectivo contado − fondo inicial (Contabilidad::Conciliacion).
module Contabilidad
  module Fuentes
    class DiferenciaCaja < Base
      def evento = "cierre"
      def alcance = ::SesionCaja.cerradas.where.not(diferencia_centavos: [ 0, nil ]).includes(:caja)
      def columna_fecha = :cerrada_at

      def asiento(sesion)
        diferencia = sesion.diferencia_centavos
        lineas = if diferencia.negative?
          [ { cuenta: :faltantes_caja, debe: -diferencia }, { cuenta: :caja, haber: -diferencia } ]
        else
          [ { cuenta: :caja, debe: diferencia }, { cuenta: :sobrantes_caja, haber: diferencia } ]
        end
        { fecha: fecha_de(sesion.cerrada_at), tienda: sesion.caja.tienda, sesion_caja: sesion, lineas: lineas,
          concepto: "#{diferencia.negative? ? "Faltante" : "Sobrante"} en el cierre de #{sesion.caja.nombre}" }
      end
    end
  end
end
