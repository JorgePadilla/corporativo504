# Recibos sin CAI que siguen pendientes de facturar (docs/DECISIONES.md, 22 de diciembre de 2026). No son ventas
# fiscales (no suman al cierre ni al SAR): el cierre y el panel los informan aparte para que no se olviden.
#
#   Reportes::RecibosPendientes.de(tiendas:, hasta: Time.current) # => cantidad y total (centavos) emitidos antes de `hasta`
module Reportes
  RecibosPendientes = Data.define(:cantidad, :total) do
    def self.de(tiendas:, hasta: Time.current)
      alcance = Recibo.estado_pendiente.where(tienda_id: tiendas.select(:id)).where(created_at: ...hasta)
      cantidad, total = alcance.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(total_centavos), 0)"))
      new(cantidad: cantidad.to_i, total: total.to_i)
    end

    def any? = cantidad.positive?
  end
end
