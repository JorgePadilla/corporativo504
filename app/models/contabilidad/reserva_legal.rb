# Reserva legal (Código de Comercio Art. 32): de la utilidad neta de cada ejercicio se separa al menos el 5 % hasta que
# la reserva llegue a la quinta parte (20 %) del capital social. Es una sugerencia: el cierre de diciembre la deja en
# borrador (Contabilidad::CierreEjercicio) y el contador la revisa (otras sociedades o una reserva mayor la cambian).
#
#   reserva = Contabilidad::ReservaLegal.new(anio: 2026)
#   reserva.utilidad   # saldo acreedor de Resultado del ejercicio al 31 de diciembre (después del cierre)
#   reserva.monto      # => min(5 % de la utilidad, tope − reserva actual); 0 sin utilidad o con la reserva completa
module Contabilidad
  class ReservaLegal
    PORCENTAJE = Rational(5, 100)
    TOPE_DEL_CAPITAL = Rational(20, 100)

    attr_reader :anio

    def initialize(anio:)
      @anio = anio
    end

    def fin = Date.new(anio, 12, 31)
    def utilidad = @utilidad ||= saldo_acreedor(:resultado_ejercicio)
    def capital = @capital ||= saldo_acreedor(:capital)
    def reserva_actual = @reserva_actual ||= saldo_acreedor(:reserva_legal)
    def tope = (capital * TOPE_DEL_CAPITAL).round(half: :up)
    def falta = [ tope - reserva_actual, 0 ].max

    def monto
      return 0 unless utilidad.positive?

      [ (utilidad * PORCENTAJE).round(half: :up), falta ].min
    end

    def explicacion
      return "sin utilidad en el ejercicio, no se separa reserva" unless utilidad.positive?
      return "el capital social está en cero en libros: regístrelo para calcular el tope del 20 %" unless capital.positive?
      return "la reserva ya llegó al 20 % del capital social" if falta.zero?

      "5 % de la utilidad de #{Dinero.lempiras(utilidad)}, con tope de #{Dinero.lempiras(tope)} (20 % del capital); reserva actual #{Dinero.lempiras(reserva_actual)}"
    end

    private
      def saldo_acreedor(clave)
        PartidaLinea.joins(:partida).merge(Partida.contabilizadas.where(fecha: ..fin))
                    .where(cuenta_contable_id: CuentaEnlace.where(clave: clave.to_s).select(:cuenta_contable_id))
                    .pick(Arel.sql("COALESCE(SUM(partida_lineas.haber_centavos - partida_lineas.debe_centavos), 0)")).to_i
      end
  end
end
