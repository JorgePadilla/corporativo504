# El barrido: contabiliza todo lo que el POS guardó y aún no tiene partida (docs/DECISIONES.md, 23 de diciembre de 2026).
# Es idempotente (correrlo dos veces no duplica: origen + evento es único en partidas y cada movimiento del kardex se
# liga una sola vez) y nunca corre dentro de la venta: si algo falla aquí, la caja sigue.
#
#   Contabilidad::Barrido.run!(empresa)              # todo lo pendiente desde la fecha de inicio (también el backfill)
#   Contabilidad::Barrido.run!(empresa, limite: 500) # a lo sumo 500 documentos (el botón "Contabilizar ahora")
#   Contabilidad::Barrido.new(empresa).pendientes    # => { "Facturas emitidas" => 3, ... } (solo los que tienen)
#
# Lo corren: Contabilidad::BarridoJob cada 5 minutos (config/recurring.yml) y al activar la empresa; el botón del panel;
# y el cierre de mes, antes de revisar el cuadre. Cada documento va en su propia transacción corta. Si uno falla, queda
# en errores_contabilizacion (con el mensaje y los intentos), se reintenta en el próximo barrido y el mes no se cierra.
module Contabilidad
  class Barrido
    FUENTES = [
      Fuentes::VentaFacturada, Fuentes::FacturaAnulada, Fuentes::NotaCreditoEmitida, Fuentes::NotaCreditoAnulada,
      Fuentes::ReciboEmitido, Fuentes::ReciboAnulado, Fuentes::DiferenciaCaja, Fuentes::MovimientoDeCaja,
      Fuentes::FondoCajaChica, Fuentes::MovimientoDeCajaChica, Fuentes::CompraRecibida, Fuentes::ConsumoInterno,
      Fuentes::ConteoAplicado, Fuentes::KardexSuelto
    ].freeze

    NOMBRES = {
      "VentaFacturada" => "Facturas emitidas", "FacturaAnulada" => "Facturas anuladas",
      "NotaCreditoEmitida" => "Notas de crédito", "NotaCreditoAnulada" => "Notas de crédito anuladas",
      "ReciboEmitido" => "Recibos", "ReciboAnulado" => "Recibos anulados", "DiferenciaCaja" => "Faltantes y sobrantes de caja",
      "MovimientoDeCaja" => "Entradas y salidas de caja", "FondoCajaChica" => "Fondos de caja chica",
      "MovimientoDeCajaChica" => "Movimientos de caja chica", "CompraRecibida" => "Compras", "ConsumoInterno" => "Consumo interno",
      "ConteoAplicado" => "Conteos físicos", "KardexSuelto" => "Movimientos sueltos del kardex"
    }.freeze

    Resultado = Data.define(:contabilizadas, :sin_importe, :errores, :quedan) do
      def to_s = "#{contabilizadas} partidas nuevas, #{errores} con error#{", quedan #{quedan} pendientes" if quedan.positive?}"
    end

    attr_reader :empresa

    def self.run!(empresa, **) = new(empresa).run!(**)

    def initialize(empresa)
      @empresa = empresa
    end

    def run!(limite: nil)
      return Resultado.new(contabilizadas: 0, sin_importe: 0, errores: 0, quedan: 0) unless empresa.contabilidad_activa?

      ActsAsTenant.with_tenant(empresa) do
        @cuenta = Hash.new(0)
        @abiertos = ErrorContabilizacion.abiertos.pluck(:origen_type, :origen_id, :evento).to_set
        catch(:limite) do
          FUENTES.each do |clase|
            fuente = clase.new(empresa)
            fuente.cada_pendiente do |origen|
              throw :limite if limite && @cuenta.values.sum >= limite
              procesar(fuente, origen)
            end
          end
        end
        CuentasPorCobrar.sincronizar!(empresa) # fase 6: el auxiliar de las facturas al crédito
        empresa.update_columns(contabilidad_barrido_at: Time.current)
        quedan = limite ? pendientes.values.sum : 0
        Resultado.new(contabilizadas: @cuenta[:ok], sin_importe: @cuenta[:omitido], errores: @cuenta[:error], quedan: quedan)
      end
    end

    # Pendientes por fuente (nombre visible => cantidad), solo las que tienen. hasta: fecha de Honduras del hecho.
    def pendientes(hasta: nil)
      ActsAsTenant.with_tenant(empresa) do
        next {} unless empresa.contabilidad_visible?

        FUENTES.to_h { |clase| [ NOMBRES.fetch(clase.name.demodulize), clase.new(empresa).pendientes(hasta: hasta).count ] }
               .select { |_, cantidad| cantidad.positive? }
      end
    end

    private
      def procesar(fuente, origen)
        tipo, id, evento = fuente.clave(origen)
        partida = fuente.contabilizar!(origen)
        @cuenta[partida ? :ok : :omitido] += 1
        resolver(tipo, id, evento)
      rescue ActiveRecord::RecordNotUnique
        resolver(tipo, id, evento) # otro barrido lo contabilizó al mismo tiempo
      rescue StandardError => error
        raise if error.is_a?(ActiveRecord::ConnectionNotEstablished)

        @cuenta[:error] += 1
        Rails.logger.warn("[contabilidad] #{tipo} #{id} #{evento}: #{error.class}: #{error.message}")
        ErrorContabilizacion.anotar!(origen_type: tipo, origen_id: id, evento: evento, mensaje: "#{error.message}")
      end

      def resolver(tipo, id, evento)
        return unless @abiertos.include?([ tipo, id, evento ])

        ErrorContabilizacion.resolver!(origen_type: tipo, origen_id: id, evento: evento)
      end
  end
end
