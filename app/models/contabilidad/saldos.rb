# Sumas de las partidas contabilizadas por cuenta (solo cuentas de movimiento; los grupos se suman por prefijo del
# código en Contabilidad::Balanza). Montos en centavos.
#
#   saldos = Contabilidad::Saldos.new(desde: Date.new(2026, 12, 1), hasta: Date.new(2026, 12, 31), tienda: nil)
#   saldos.movimientos        # => { cuenta_id => [debe, haber] } del rango
#   saldos.anteriores         # => { cuenta_id => [debe, haber] } antes de desde
#   saldos.saldo(cuenta)      # => saldo al final del rango, con el signo de su naturaleza (positivo = normal)
#
# tienda: solo las líneas de esa tienda (centro de costo); nil = todas.
module Contabilidad
  class Saldos
    attr_reader :desde, :hasta, :tienda

    def initialize(desde:, hasta:, tienda: nil)
      @desde = desde
      @hasta = hasta
      @tienda = tienda
    end

    def movimientos = @movimientos ||= sumas(partidas.where(fecha: desde..hasta))
    def anteriores = @anteriores ||= sumas(partidas.where(fecha: ...desde))

    def saldo_inicial(cuenta) = con_signo(cuenta, anteriores)
    def saldo(cuenta) = saldo_inicial(cuenta) + con_signo(cuenta, movimientos)

    private
      def partidas = Partida.contabilizadas

      def sumas(alcance)
        lineas = PartidaLinea.joins(:partida).merge(alcance)
        lineas = lineas.where(tienda_id: tienda.id) if tienda
        lineas.group(:cuenta_contable_id).pluck(:cuenta_contable_id, Arel.sql("SUM(debe_centavos)"), Arel.sql("SUM(haber_centavos)"))
              .to_h { |id, debe, haber| [ id, [ debe.to_i, haber.to_i ] ] }
      end

      def con_signo(cuenta, sumas)
        debe, haber = sumas.fetch(cuenta.id, [ 0, 0 ])
        cuenta.signo * (debe - haber)
      end
  end
end
