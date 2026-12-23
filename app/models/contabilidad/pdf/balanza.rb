# PDF de la Balanza de comprobación (Contabilidad::Balanza).
module Contabilidad
  module Pdf
    class Balanza < Reportes::Pdf::Documento
      def initialize(balanza, **encabezado)
        super(**encabezado)
        @balanza = balanza
      end

      private
        def cuerpo(pdf)
          b = @balanza
          parrafo pdf, (b.cuadra? ? "La balanza cuadra (debe = haber)." : "La balanza NO cuadra."), size: 9, color: TENUE
          filas = b.filas.map do |f|
            [ f.cuenta.codigo, f.cuenta.nombre, dinero(f.saldo_inicial), dinero(f.debe), dinero(f.haber), dinero(f.saldo_final) ]
          end
          filas << [ "Total", "", "", dinero(b.total_debe), dinero(b.total_haber), "" ]
          tabla pdf, [ "Código", "Cuenta", "Saldo inicial", "Debe", "Haber", "Saldo final" ], filas, derecha: [ 2, 3, 4, 5 ],
                negrita_ultima: true
        end
    end
  end
end
