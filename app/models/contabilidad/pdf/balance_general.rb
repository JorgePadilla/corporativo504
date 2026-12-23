# PDF del Balance General (Contabilidad::BalanceGeneral).
module Contabilidad
  module Pdf
    class BalanceGeneral < Reportes::Pdf::Documento
      include Estados

      def initialize(balance, **encabezado)
        super(**encabezado)
        @balance = balance
      end

      private
        def cuerpo(pdf)
          bg = @balance
          parrafo pdf, (bg.cuadra? ? "Cuadra: Activo = Pasivo + Patrimonio." : "NO cuadra: diferencia #{dinero(bg.diferencia)}."), size: 9, color: TENUE
          estado(pdf, bg.secciones, [ "Saldo" ], resumen: resumen_balance(bg))
        end
    end
  end
end
