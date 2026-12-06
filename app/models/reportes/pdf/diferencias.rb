# PDF de diferencias de caja por cajero (Reportes::DiferenciasCaja).
module Reportes
  module Pdf
    class Diferencias < Documento
      def initialize(diferencias, **encabezado)
        super(**encabezado)
        @diferencias = diferencias
      end

      private
        def cuerpo(pdf)
          d = @diferencias
          seccion pdf, "Por cajero"
          filas = d.por_cajero.map do |c|
            [ c.usuario.nombre, c.turnos, dinero(c.faltante), dinero(c.sobrante), dinero(c.neto) ]
          end
          filas << [ "Total", d.turnos.size, dinero(d.faltante), dinero(d.sobrante), dinero(d.neto) ] if filas.any?
          tabla pdf, [ "Cajero", "Turnos", "Faltante", "Sobrante", "Neto" ], filas, derecha: [ 1, 2, 3, 4 ],
                                                                                  negrita_ultima: true

          seccion pdf, "Turnos cerrados"
          tabla pdf, [ "Caja", "Cajero", "Cierre", "Esperado", "Contado", "Diferencia" ],
                d.turnos.map { |t|
                  [ t.caja.nombre, t.usuario.nombre, Formato.fecha_hora(t.cerrada_at),
                    dinero(t.efectivo_esperado_guardado_centavos), dinero(t.efectivo_contado_centavos),
                    dinero(t.diferencia_centavos) ]
                }, derecha: [ 3, 4, 5 ]
        end
    end
  end
end
