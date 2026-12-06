# Sequence de invoicehn sobre `series_documento` (un contador por caja y tipo de documento).
#
# `allocate` avanza el contador **dentro de un savepoint** (`transaction(requires_new: true)`), entrega el
# correlativo al bloque (la emisión: elegir CAI, validar, guardar la factura) y, si el bloque lanza, el
# savepoint se deshace: el contador queda igual y la factura no existe. Si el llamador ya abrió una
# transacción (la venta de pos), todo queda dentro de ella.
#
# El candado: en SQLite Rails abre las transacciones con BEGIN IMMEDIATE (toma el candado de escritura de
# la base al empezar), así que dos cajas no pueden leer el mismo número: la segunda espera (busy timeout)
# a que la primera confirme. Sin huecos ni repetidos.
class Facturacion::InvoicehnSequence
  attr_reader :empresa

  def initialize(empresa:)
    @empresa = empresa
  end

  def allocate(identifier)
    ActsAsTenant.with_tenant(empresa) do
      caja, tipo = Facturacion::Identificador.resolver!(identifier)
      SerieDocumento.transaction(requires_new: true) do
        correlativo = Facturacion::Identificador.correlativo(identifier, SerieDocumento.avanzar!(caja, tipo))
        block_given? ? yield(correlativo) : correlativo
      end
    end
  end

  def peek(identifier) = Facturacion::Identificador.correlativo(identifier, issued_count(identifier) + 1)

  def issued_count(identifier)
    ActsAsTenant.with_tenant(empresa) do
      caja, tipo = Facturacion::Identificador.resolver!(identifier)
      SerieDocumento.ultimo_numero(caja, tipo)
    end
  end
end
