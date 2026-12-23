# Valor contable de un movimiento del kardex: cantidad × costo unitario, en centavos, redondeado una vez por movimiento
# (medio hacia arriba, lejos del cero: el valor de −x es −valor de x). Positivo = entra inventario.
#
#   Contabilidad::ValorKardex.de(movimiento)        # => Integer
#   MovimientoInventario.sum(Arel.sql(Contabilidad::ValorKardex::SQL))   # la misma cuenta en SQLite
module Contabilidad
  module ValorKardex
    # División entera de SQLite: trunca hacia el cero, así que sumar ±500 antes redondea medio lejos del cero.
    SQL = "((movimientos_inventario.cantidad_milesimas * movimientos_inventario.costo_unit_centavos + " \
          "CASE WHEN movimientos_inventario.cantidad_milesimas * movimientos_inventario.costo_unit_centavos >= 0 " \
          "THEN 500 ELSE -500 END) / 1000)".freeze

    module_function

    def de(movimiento) = Rational(movimiento.cantidad_milesimas * movimiento.costo_unit_centavos, Cantidad::ESCALA).round(half: :up)

    def suma(movimientos) = movimientos.sum(Arel.sql(SQL)).to_i
  end
end
