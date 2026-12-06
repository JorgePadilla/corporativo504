# Ledger de invoicehn (Art. 53 num. 1). No escribe nada: la tabla `facturas` es el libro, y la integración
# con el inventario la hace el kardex (pos y fiscal lo llaman en la misma transacción que la emisión).
# Nunca rechaza un asiento, así que la emisión no tiene que deshacer nada por su culpa.
class Facturacion::InvoicehnLedger
  def record(document, event: :emision) # rubocop:disable Lint/UnusedMethodArgument
    document
  end

  # La exportación al SAR (Art. 53 num. 5) sale de `facturas` (frente reportes), no de aquí.
  def entries(from: nil, to: nil) = [] # rubocop:disable Lint/UnusedMethodArgument
end
