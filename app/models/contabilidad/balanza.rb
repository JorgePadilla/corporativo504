# Balanza de comprobación del rango: por cuenta, saldo inicial, debe, haber y saldo final (con el signo de su
# naturaleza). Los grupos suman a sus cuentas hijas. Cuadra cuando el total del debe es igual al del haber.
#
#   balanza = Contabilidad::Balanza.new(desde:, hasta:, tienda: nil)
#   balanza.filas      # => [Fila(cuenta, saldo_inicial, debe, haber, saldo_final)], solo cuentas con saldo o movimiento
#   balanza.cuadra?
module Contabilidad
  class Balanza
    Fila = Data.define(:cuenta, :saldo_inicial, :debe, :haber, :saldo_final) do
      def grupo? = !cuenta.acepta_movimiento?
    end

    attr_reader :saldos

    delegate :desde, :hasta, :tienda, to: :saldos

    def initialize(desde:, hasta:, tienda: nil)
      @saldos = Saldos.new(desde:, hasta:, tienda:)
    end

    def filas
      @filas ||= begin
        cuentas = CuentaContable.en_orden.to_a
        movimiento = cuentas.select(&:acepta_movimiento?)
        cuentas.filter_map do |cuenta|
          incluidas = cuenta.acepta_movimiento? ? [ cuenta ] : movimiento.select { |hija| hija.codigo.start_with?(cuenta.codigo) }
          fila = sumar(cuenta, incluidas)
          fila if [ fila.saldo_inicial, fila.debe, fila.haber, fila.saldo_final ].any?(&:nonzero?)
        end
      end
    end

    def total_debe = de_movimiento.sum(&:debe)
    def total_haber = de_movimiento.sum(&:haber)
    def cuadra? = total_debe == total_haber

    private
      def de_movimiento = filas.reject(&:grupo?)

      # El saldo de un grupo se expresa con la naturaleza del grupo (una contracuenta deudora resta en un grupo acreedor).
      def sumar(cuenta, incluidas)
        debe = incluidas.sum { |c| saldos.movimientos.fetch(c.id, [ 0, 0 ])[0] }
        haber = incluidas.sum { |c| saldos.movimientos.fetch(c.id, [ 0, 0 ])[1] }
        anterior = incluidas.sum { |c| saldos.anteriores.fetch(c.id, [ 0, 0 ]).then { |d, h| d - h } }
        inicial = cuenta.signo * anterior
        Fila.new(cuenta: cuenta, saldo_inicial: inicial, debe: debe, haber: haber, saldo_final: inicial + cuenta.signo * (debe - haber))
      end
  end
end
