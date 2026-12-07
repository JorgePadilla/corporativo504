# Sequence de invoicehn sobre `series_documento` (un contador por caja y tipo de documento).
#
# `allocate` avanza el contador **dentro de un savepoint** (`transaction(requires_new: true)`), entrega el
# correlativo al bloque (la emisión: elegir CAI, validar, guardar la factura) y, si el bloque lanza, el
# savepoint se deshace: el contador queda igual y la factura no existe. Si el llamador ya abrió una
# transacción (la venta de pos), todo queda dentro de ella.
#
# El candado: en SQLite Rails abre las transacciones con BEGIN IMMEDIATE (toma el candado de escritura de
# la base al empezar), así que dos cajas no pueden leer el mismo número: la segunda espera (busy timeout)
# a que la primera confirme. Sin huecos ni repetidos (salvo el salto de la renovación del CAI, que el aviso del
# Art. 42 justifica: SerieDocumento::Numeracion).
#
# `peek` es el número que se emitirá (con ese salto); `issued_count`, el último consumido. Con `precarga:`
# (Facturacion::Precarga) las dos leen lo ya cargado: solo para la salud del CAI, nunca para emitir.
class Facturacion::InvoicehnSequence
  attr_reader :empresa, :precarga

  def initialize(empresa:, precarga: nil)
    @empresa = empresa
    @precarga = precarga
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

  def peek(identifier)
    ActsAsTenant.with_tenant(empresa) do
      caja, tipo = resolver!(identifier)
      siguiente = SerieDocumento.siguiente_numero(caja, tipo, rangos: precarga&.rangos(caja, tipo), ultimo: ultimo(caja, tipo))
      Facturacion::Identificador.correlativo(identifier, siguiente)
    end
  end

  def issued_count(identifier)
    ActsAsTenant.with_tenant(empresa) { ultimo(*resolver!(identifier)) }
  end

  private
    def resolver!(identifier)
      return Facturacion::Identificador.resolver!(identifier) unless precarga

      precarga.resolver(identifier) or
        raise Invoicehn::NoAuthorization, "la empresa no tiene una caja con el identificador #{identifier}"
    end

    def ultimo(caja, tipo) = precarga ? precarga.ultimo_numero(caja, tipo) : SerieDocumento.ultimo_numero(caja, tipo)
end
