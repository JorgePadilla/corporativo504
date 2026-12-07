# Topes de lo que se escribe en los formularios del inventario. Muy por encima de lo que vende una pulpería o una
# ferretería, y muy por debajo de lo que cabe en un INTEGER de SQLite (8 bytes): cantidad × costo en el valor del
# inventario (999,999,999 × 999,999,999 ≈ 10^18 < 9.2 × 10^18) no se desborda. También atrapa un código de barras
# escaneado por error en el campo de cantidad.
#
#   Inventario::Limites.cantidad_excedida?(1_000_000_000)  # => true  (más de 999,999.999 unidades)
#   Inventario::Limites.monto_excedido?(999_999_999)       # => false (L 9,999,999.99 sí)
#   Inventario::Limites.mensaje_cantidad                   # => "es demasiado grande (máximo 999,999.999)"
module Inventario
  module Limites
    CANTIDAD_MAXIMA_MILESIMAS = 999_999_999 # 999,999.999 unidades
    MONTO_MAXIMO_CENTAVOS = 999_999_999     # L 9,999,999.99

    module_function

    def cantidad_excedida?(milesimas) = milesimas.is_a?(Integer) && milesimas.abs > CANTIDAD_MAXIMA_MILESIMAS
    def monto_excedido?(centavos) = centavos.is_a?(Integer) && centavos.abs > MONTO_MAXIMO_CENTAVOS

    def mensaje_cantidad = "es demasiado grande (máximo #{Cantidad.formatear(CANTIDAD_MAXIMA_MILESIMAS)})"
    def mensaje_monto = "es demasiado grande (máximo #{Dinero.lempiras(MONTO_MAXIMO_CENTAVOS)})"
  end
end
