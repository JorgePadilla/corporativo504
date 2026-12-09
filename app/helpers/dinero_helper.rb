module DineroHelper
  # lempiras(8550) => "L 85.50". Ver Dinero.lempiras.
  def lempiras(centavos, vacio: "—") = Dinero.lempiras(centavos, vacio: vacio)

  # dolares(7595) => "US$ 75.95" (consola plataforma). Ver Dinero.dolares.
  def dolares(centavos, vacio: "—") = Dinero.dolares(centavos, vacio: vacio)

  # cantidad(1500) => "1.5"; cantidad(1500, unidad: "LB") => "1.5 LB". Ver Cantidad.formatear.
  def cantidad(milesimas, unidad: nil) = Cantidad.formatear(milesimas, unidad: unidad)
end
