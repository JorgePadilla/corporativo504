# Libro Mayor de una cuenta en el rango: saldo inicial, cada movimiento con su saldo acumulado y saldo final, con el
# signo de la naturaleza de la cuenta. Una cuenta de grupo muestra los movimientos de todas sus hijas.
#
#   mayor = Contabilidad::Mayor.new(cuenta:, desde:, hasta:, tienda: nil)
#   mayor.movimientos   # => [Movimiento(fecha, partida, linea, debe, haber, saldo)]
module Contabilidad
  class Mayor
    Movimiento = Data.define(:fecha, :partida, :linea, :debe, :haber, :saldo)

    attr_reader :cuenta, :desde, :hasta, :tienda

    def initialize(cuenta:, desde:, hasta:, tienda: nil)
      @cuenta = cuenta
      @desde = desde
      @hasta = hasta
      @tienda = tienda
    end

    def saldo_inicial
      @saldo_inicial ||= cuenta.signo * lineas.merge(Partida.where(fecha: ...desde)).sum("debe_centavos - haber_centavos")
    end

    def movimientos
      @movimientos ||= begin
        saldo = saldo_inicial
        lineas.merge(Partida.where(fecha: desde..hasta)).includes(:partida, :tienda)
              .order("partidas.fecha, partidas.numero, partidas.contabilizada_at, partidas.id, partida_lineas.id").map do |linea|
          saldo += cuenta.signo * (linea.debe_centavos - linea.haber_centavos)
          Movimiento.new(fecha: linea.partida.fecha, partida: linea.partida, linea: linea, debe: linea.debe_centavos,
                         haber: linea.haber_centavos, saldo: saldo)
        end
      end
    end

    def total_debe = movimientos.sum(&:debe)
    def total_haber = movimientos.sum(&:haber)
    def saldo_final = movimientos.last&.saldo || saldo_inicial

    private
      def lineas
        cuentas = CuentaContable.where("codigo LIKE ?", "#{CuentaContable.sanitize_sql_like(cuenta.codigo)}%").select(:id)
        alcance = PartidaLinea.joins(:partida).merge(Partida.contabilizadas).where(cuenta_contable_id: cuentas)
        tienda ? alcance.where(tienda_id: tienda.id) : alcance
      end
  end
end
