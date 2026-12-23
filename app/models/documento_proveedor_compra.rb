# Qué compra del bodeguero (Compra, ya en el kardex) cubre una factura de compra de un proveedor. valor_centavos: lo que la
# compra dejó en "Compras recibidas por facturar" (la partida de su recepción). Una compra tiene una sola factura vigente;
# anular la factura la libera (liberado_at) para registrarla de nuevo.
class DocumentoProveedorCompra < ApplicationRecord
  acts_as_tenant :empresa

  belongs_to :documento_proveedor
  belongs_to :compra

  scope :vigentes, -> { where(liberado_at: nil) }

  # Lo que la compra dejó por facturar: su partida de recepción (si el barrido aún no la contabilizó, la contabiliza ya).
  def self.valor_por_facturar(compra)
    empresa = ActsAsTenant.current_tenant
    if compra.created_at < Reportes::Periodo.dia(empresa.contabilidad_desde).begin
      raise Contabilidad::Error, "La compra ##{compra.id} es anterior al inicio de la contabilidad: va en la apertura."
    end

    fuente = Contabilidad::Fuentes::CompraRecibida.new(empresa)
    partida = Partida.find_by(origen: compra, evento: fuente.evento) || fuente.contabilizar!(compra)
    return 0 if partida.nil?

    cuentas = CuentaEnlace.where(clave: "compras_por_facturar").select(:cuenta_contable_id)
    partida.lineas.where(cuenta_contable_id: cuentas).sum("haber_centavos - debe_centavos")
  end
end
