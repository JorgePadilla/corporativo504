# Error de la emisión con un mensaje en español para mostrarle al usuario (caja, pantallas de fiscal).
# Facturacion::Emision convierte en este error todo lo que invoicehn rechaza: CAI vencido o agotado,
# sesión cerrada, identidad faltante sobre L 10,000, nota de crédito sin RTN, modo de precio distinto...
class Facturacion::Error < StandardError
end
