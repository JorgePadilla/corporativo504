# Pagos a un documento de proveedor (fase 5): por caja (con el turno si sale de la gaveta), banco o caja chica. Se
# contabilizan al registrarlos; solo el pago por banco se anula (partida espejo).
module Contabilidad
  class PagosProveedorController < BaseController
    def create
      documento = DocumentoProveedor.find(params[:documento_proveedor_id])
      authorize [ :contabilidad, :cuentas_por_pagar ], :pagar?
      datos = params.expect(pago_proveedor: %i[monto fecha medio cuenta_bancaria_id tienda_id sesion_caja_id referencia]).to_h.symbolize_keys
      datos[:tienda_id] = nil unless tiendas_filtro.any? { |t| t.id.to_s == datos[:tienda_id].to_s }
      datos[:sesion_caja_id] = nil unless datos[:medio] == "caja" && SesionCaja.abierta.exists?(id: datos[:sesion_caja_id])
      datos[:cuenta_bancaria_id] = nil unless datos[:medio] == "banco"
      PagoProveedor.registrar!(documento: documento, usuario: Current.usuario, **datos)
      redirect_to contabilidad_documento_proveedor_path(documento), notice: "Pago registrado y contabilizado."
    rescue ActiveRecord::RecordInvalid => error
      redirect_to contabilidad_documento_proveedor_path(documento), alert: error.record.errors.full_messages.to_sentence.presence || error.message
    rescue Contabilidad::Error => error
      redirect_to contabilidad_documento_proveedor_path(documento), alert: error.message
    end

    def anular
      pago = PagoProveedor.find(params[:id])
      authorize [ :contabilidad, :cuentas_por_pagar ], :pagar?
      pago.anular!(motivo: params[:motivo], usuario: Current.usuario)
      redirect_to contabilidad_documento_proveedor_path(pago.documento_proveedor), notice: "Pago anulado (partida espejo)."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_documento_proveedor_path(pago.documento_proveedor), alert: error.message
    end
  end
end
