# Dinero en centavos INTEGER (nunca float). Formato de Honduras: "L 1,234.56".
#
#   Dinero.lempiras(8550)      # => "L 85.50"
#   Dinero.lempiras(-1200)     # => "-L 12.00"
#   Dinero.lempiras(nil)       # => "—"
#
# En vistas: helper lempiras(centavos) (DineroHelper) o MoneyComponent.
module Dinero
  module_function

  def lempiras(centavos, vacio: "—")
    return vacio if centavos.nil?
    raise TypeError, "centavos debe ser Integer, no #{centavos.class}" unless centavos.is_a?(Integer)

    signo = centavos.negative? ? "-" : ""
    enteros, fraccion = centavos.abs.divmod(100)
    "#{signo}L #{enteros.to_s.reverse.scan(/\d{1,3}/).join(",").reverse}.#{format("%02d", fraccion)}"
  end
end
