# Libro Diario resumido: por día y por fuente (facturas, recibos, caja, inventario, manuales...), la suma de cada
# cuenta. Con miles de ventas al mes, el Diario detallado no se lee; este sí, y cuadra igual (mismas partidas).
#
#   resumen = Contabilidad::DiarioResumido.new(desde:, hasta:)
#   resumen.grupos   # => [Grupo(fecha, fuente, partidas, lineas: [[CuentaContable, debe, haber]])]
module Contabilidad
  class DiarioResumido
    Grupo = Data.define(:fecha, :fuente, :partidas, :lineas) do
      def total_debe = lineas.sum { _2 }
      def total_haber = lineas.sum { _3 }
    end

    FUENTES = { "Factura" => "Facturas y notas de crédito", "Recibo" => "Recibos", "SesionCaja" => "Cierres de caja",
                "MovimientoCaja" => "Entradas y salidas de caja", "CajaChica" => "Fondos de caja chica",
                "MovimientoCajaChica" => "Caja chica", "Compra" => "Compras", "OrdenConsumo" => "Consumo interno",
                "ConteoInventario" => "Conteos físicos", "MovimientoInventario" => "Movimientos de inventario" }.freeze
    TIPOS = { "manual" => "Partidas manuales", "apertura" => "Apertura", "ajuste" => "Ajustes", "cierre" => "Cierre",
              "reversion" => "Reversiones", "automatica" => "Automáticas" }.freeze

    attr_reader :desde, :hasta

    def initialize(desde:, hasta:)
      @desde = desde
      @hasta = hasta
    end

    def grupos
      @grupos ||= begin
        fuente = Arel.sql("COALESCE(partidas.origen_type, partidas.tipo)")
        filas = PartidaLinea.joins(:partida).merge(Partida.contabilizadas.entre(desde, hasta))
                            .group("partidas.fecha", fuente, :cuenta_contable_id)
                            .pluck("partidas.fecha", fuente, :cuenta_contable_id, Arel.sql("SUM(debe_centavos)"), Arel.sql("SUM(haber_centavos)"))
        conteos = Partida.contabilizadas.entre(desde, hasta).group(:fecha, fuente).count
        cuentas = CuentaContable.where(id: filas.map { _3 }.uniq).index_by(&:id)
        filas.group_by { |fecha, f, *| [ fecha, f ] }.sort_by { |(fecha, f), _| [ fecha, nombre(f) ] }.map do |(fecha, f), del_grupo|
          lineas = del_grupo.map { |_, _, cuenta_id, debe, haber| [ cuentas.fetch(cuenta_id), debe.to_i, haber.to_i ] }
                            .sort_by { |cuenta, debe, _| [ debe.positive? ? 0 : 1, cuenta.codigo ] }
          Grupo.new(fecha: fecha.is_a?(Date) ? fecha : Date.iso8601(fecha.to_s), fuente: nombre(f),
                    partidas: conteos.fetch([ fecha, f ], 0), lineas: lineas)
        end
      end
    end

    def total_debe = grupos.sum(&:total_debe)
    def total_haber = grupos.sum(&:total_haber)

    private
      def nombre(fuente) = FUENTES[fuente] || TIPOS[fuente] || fuente.to_s
  end
end
