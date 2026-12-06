# Frente dueño: fiscal (docs/CONTRATOS.md). Aquí va lo que ese frente agrega a Factura,
# para no editar app/models/factura.rb (que es de la fundación).
#
# Una factura se emite solo con Facturacion::Emision (invoicehn); aquí se lee lo emitido.
module Factura::Emision
  extend ActiveSupport::Concern

  # El documento de invoicehn tal como se emitió (con su modo de precio, su CAI y, si está anulado,
  # la leyenda ANULADA). Es lo que se imprime en 80 mm y lo que valida `validate!`.
  def documento_fiscal = Invoicehn::Invoice.from_h(documento)

  def cliente_identificado? = cliente_rtn.present? || cliente_identidad.present?
end
