# PDF del Libro Mayor de una cuenta (Contabilidad::Mayor).
module Contabilidad
  module Pdf
    class Mayor < Reportes::Pdf::Documento
      def initialize(mayor, **encabezado)
        super(**encabezado)
        @mayor = mayor
      end

      private
        def cuerpo(pdf)
          m = @mayor
          filas = [ [ "", "", "Saldo inicial", "", "", dinero(m.saldo_inicial) ] ]
          m.movimientos.each do |mov|
            filas << [ Reportes::Formato.fecha(mov.fecha), mov.partida.numero_visible, mov.partida.concepto,
                       (dinero(mov.debe) if mov.debe.positive?).to_s, (dinero(mov.haber) if mov.haber.positive?).to_s, dinero(mov.saldo) ]
          end
          filas << [ "", "", "Saldo final", dinero(m.total_debe), dinero(m.total_haber), dinero(m.saldo_final) ]
          tabla pdf, [ "Fecha", "Partida", "Concepto", "Debe", "Haber", "Saldo" ], filas, derecha: [ 3, 4, 5 ], negrita_ultima: true
        end
    end
  end
end
