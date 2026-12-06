# Lo que la salud del CAI necesita de varias cajas de una empresa, cargado en tres consultas (cajas con su tienda,
# rangos CAI y series), para que /fiscal/cai no haga consultas por caja (Facturacion::SaludCai.de_cajas).
#
#   precarga = Facturacion::Precarga.new(empresa:, cajas:)
#   Facturacion::InvoicehnStore.new(empresa:, precarga:)     # authorizations_for / active_authorization
#   Facturacion::InvoicehnSequence.new(empresa:, precarga:)  # peek / issued_count
#
# Solo para leer: la emisión (allocate, save_document) nunca la usa, siempre lee la base dentro de su transacción.
class Facturacion::Precarga
  attr_reader :empresa

  def initialize(empresa:, cajas:)
    @empresa = empresa
    ActsAsTenant.with_tenant(empresa) do
      @cajas = Caja.where(id: cajas.map(&:id)).includes(:tienda).index_by { |caja| [ caja.tienda.establecimiento, caja.punto_emision ] }
      ids = @cajas.values.map(&:id)
      @rangos = CaiRango.where(caja_id: ids).order(:rango_inicial).to_a.group_by { |rango| [ rango.caja_id, rango.tipo_documento ] }
      @ultimos = SerieDocumento.where(caja_id: ids).pluck(:caja_id, :tipo_documento, :ultimo_numero)
                               .to_h { |caja_id, tipo, ultimo| [ [ caja_id, tipo ], ultimo ] }
    end
  end

  # Como Facturacion::Identificador.resolver: [caja, :factura] o nil.
  def resolver(identificador)
    establecimiento, punto_emision, codigo = identificador.to_s.split("-")
    tipo = CaiRango::TIPOS_DOCUMENTO.key(codigo)
    caja = @cajas[[ establecimiento, punto_emision ]]
    caja && tipo && [ caja, tipo ]
  end

  # Todos los rangos de la caja y tipo (activos o no), por rango_inicial.
  def rangos(caja, tipo) = @rangos.fetch([ caja.id, tipo.to_s ], [])

  def ultimo_numero(caja, tipo) = @ultimos.fetch([ caja.id, tipo.to_s ], 0)
end
