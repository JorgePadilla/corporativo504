# Rechazo de un cobro porque algún descuento pasa del límite sin autorización (Ventas::LimiteDescuento) y nadie lo
# autorizó, o el PIN no sirvió. `lineas` son las Ventas::LimiteDescuento::Linea que pasan del límite: la pantalla
# de venta las explica y pide quién autoriza y su PIN.
class Ventas::DescuentoRequiereAutorizacion < Ventas::Error
  attr_reader :lineas

  def initialize(lineas, motivo = nil)
    @lineas = lineas
    detalle = lineas.map do |linea|
      "#{linea.producto.nombre}: descuento de #{Dinero.lempiras(linea.descuento)}, sin autorización hasta #{Dinero.lempiras(linea.libre)}"
    end
    super([ motivo || "Este descuento necesita la autorización de un administrador o supervisor.", *detalle ].join(" · "))
  end
end
