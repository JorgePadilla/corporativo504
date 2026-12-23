# Filas de un estado financiero a partir de las sumas por cuenta (Contabilidad::Saldos): cada cuenta de los tipos pedidos
# (grupo o de movimiento) con su monto en cada columna, expresado con la naturaleza de la propia cuenta. Un grupo suma
# a sus hijas por prefijo del código; una contracuenta (depreciación acumulada, devoluciones) resta en su grupo.
#
#   sumas = [ saldos_mes.movimientos, saldos_anio.movimientos ]          # una por columna
#   Contabilidad::Arbol.filas(%w[ingreso], sumas, cuentas: CuentaContable.en_orden.to_a, nivel: 3)
#   # => [Fila(cuenta, montos: [10_000, 25_000]), ...] solo las que tienen algún monto
#   Contabilidad::Arbol.neto_de(%w[ingreso costo gasto], sumas.first, cuentas)   # debe − haber de esos tipos
module Contabilidad
  module Arbol
    Fila = Data.define(:cuenta, :montos) do
      def grupo? = !cuenta.acepta_movimiento?
      def nivel = cuenta.nivel
      def monto = montos.first
    end

    module_function

    def filas(tipos, sumas, cuentas:, nivel: nil)
      del_tipo = cuentas.select { |cuenta| tipos.include?(cuenta.tipo) }
      movimiento = del_tipo.select(&:acepta_movimiento?)
      del_tipo.filter_map do |cuenta|
        next if nivel && cuenta.nivel > nivel

        incluidas = cuenta.acepta_movimiento? ? [ cuenta ] : movimiento.select { |hija| hija.codigo.start_with?(cuenta.codigo) }
        montos = sumas.map { |suma| cuenta.signo * incluidas.sum { |c| neto(suma, c) } }
        Fila.new(cuenta: cuenta, montos: montos) if montos.any?(&:nonzero?)
      end
    end

    def neto_de(tipos, suma, cuentas)
      cuentas.select { |c| c.acepta_movimiento? && tipos.include?(c.tipo) }.sum { |c| neto(suma, c) }
    end

    def neto(suma, cuenta) = suma.fetch(cuenta.id, [ 0, 0 ]).then { |debe, haber| debe - haber }
  end
end
