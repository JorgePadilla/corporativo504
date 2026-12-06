# Frente dueño: fiscal (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Factura,
# para no editar app/models/factura.rb (que es de la fundación).
#
# Una factura se emite solo con Facturacion::Emision (invoicehn); aquí se lee lo emitido.
# Llamar con el tenant fijado.
module Factura::Emision
  extend ActiveSupport::Concern

  # El documento de invoicehn tal como se emitió (con su modo de precio, su CAI y, si está anulado,
  # la leyenda ANULADA). Es lo que se imprime en 80 mm y lo que valida `validate!`.
  def documento_fiscal = Invoicehn::Invoice.from_h(documento)

  def cliente_identificado? = cliente_rtn.present? || cliente_identidad.present?

  # Notas de crédito (06) vigentes sobre esta factura: lo que ya se devolvió.
  def notas_credito_emitidas = notas.nota_credito.emitida

  # Una factura con notas emitidas no se anula: la anulación devolvería otra vez el stock y el dinero
  # que la nota ya devolvió. Primero se anula la nota. Con el tenant de la propia factura (solo lee sus notas),
  # para que la política responda igual dentro y fuera de un request.
  def con_notas_emitidas? = ActsAsTenant.with_tenant(empresa) { notas.emitida.exists? }

  # Lo facturado y lo ya devuelto por producto: { producto_id => { cantidad:, descuento: } } (milésimas y centavos).
  def facturado_por_producto = sumas_por_producto(items)
  def devuelto_por_producto = sumas_por_producto(FacturaItem.where(factura_id: notas_credito_emitidas.select(:id)))

  # Lo que todavía se puede devolver con notas de crédito (centavos).
  def saldo_devolvible_centavos(excepto: nil)
    total_centavos - notas_credito_emitidas.where.not(id: excepto).sum(:total_centavos)
  end

  # Precio unitario con el que se facturó el producto (el primero, si aparece en varias líneas).
  def precio_facturado_centavos(producto) = items.where(producto: producto).order(:id).pick(:precio_unit_centavos)

  private
    def sumas_por_producto(alcance)
      alcance.where.not(producto_id: nil).group(:producto_id)
             .pluck(:producto_id, Arel.sql("SUM(cantidad_milesimas)"), Arel.sql("SUM(descuento_centavos)"))
             .to_h { |producto_id, cantidad, descuento| [ producto_id, { cantidad: cantidad.to_i, descuento: descuento.to_i } ] }
    end
end
