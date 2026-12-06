# Rechazo de un cobro con un mensaje en español para el cajero (pago que no alcanza, cantidad o descuento
# no válidos, venta repetida...). Los rechazos fiscales llegan como Facturacion::Error.
class Ventas::Error < StandardError
end
