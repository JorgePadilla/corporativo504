# Auxiliar de cuentas por cobrar (fase 6): crea la CuentaPorCobrar de cada factura al crédito desde el inicio de la
# contabilidad que aún no la tiene. La corre el barrido (Contabilidad::Barrido) y la pantalla de cuentas por cobrar.
# Idempotente (índice único por factura).
#
#   Contabilidad::CuentasPorCobrar.sincronizar!(empresa)   # => cuántas creó
module Contabilidad
  module CuentasPorCobrar
    module_function

    def sincronizar!(empresa)
      return 0 unless empresa.contabilidad_visible?

      ActsAsTenant.with_tenant(empresa) do
        desde = Reportes::Periodo.dia(empresa.contabilidad_desde).begin
        con_credito = ::Pago.where(forma: "credito", recibo_id: nil).select(:factura_id)
        ya = CuentaPorCobrar.vigentes.where.not(factura_id: nil).select(:factura_id)
        facturas = ::Factura.factura.where(created_at: desde..).where(id: con_credito).where.not(id: ya).includes(:pagos).order(:id)
        facturas.find_each.count do |factura|
          fecha = factura.created_at.in_time_zone(Reportes::Periodo::ZONA).to_date
          CuentaPorCobrar.create!(origen: "venta", factura: factura, cliente_id: factura.cliente_id, cliente_nombre: factura.cliente_nombre,
                                  tienda_id: factura.tienda_id, fecha: fecha, vencimiento: fecha + CuentaPorCobrar::DIAS_CREDITO,
                                  monto_centavos: factura.pagos.select { |p| p.forma == "credito" }.sum(&:monto_centavos))
        rescue ActiveRecord::RecordNotUnique
          false
        end
      end
    end
  end
end
