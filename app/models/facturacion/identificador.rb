# El identificador de invoicehn ("000-001-01": establecimiento - punto de emisión - tipo de documento)
# visto desde la base: la Caja de la empresa con esa tienda y ese punto de emisión, y el tipo de documento
# como clave del enum (:factura, :nota_credito, :nota_debito). Llamar con el tenant fijado.
module Facturacion::Identificador
  module_function

  # => [caja, :factura] o nil si la empresa no tiene esa caja o el tipo no existe.
  def resolver(identificador)
    establecimiento, punto_emision, codigo = identificador.to_s.split("-")
    tipo = CaiRango::TIPOS_DOCUMENTO.key(codigo)
    return if tipo.nil?

    caja = Caja.joins(:tienda).find_by(punto_emision: punto_emision, tiendas: { establecimiento: establecimiento })
    caja && [ caja, tipo ]
  end

  def resolver!(identificador)
    resolver(identificador) or
      raise Invoicehn::NoAuthorization, "la empresa no tiene una caja con el identificador #{identificador}"
  end

  def correlativo(identificador, numero)
    Invoicehn::Correlative.parse(format("%<id>s-%<n>08d", id: identificador, n: numero))
  end
end
