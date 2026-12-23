# Cierre diario, semanal (lunes a domingo) o mensual, en hora de Honduras (Reportes::Periodo).
# Ventas = facturas 01 emitidas; las notas de crédito 06 emitidas se restan; las anuladas no cuentan
# (se informan aparte). Montos en centavos.
#
#   cierre = Reportes::Cierre.new(periodo: "semana", fecha: Date.new(2026, 12, 5), tiendas: Current.tiendas_permitidas)
#   cierre.ventas.total         # facturas del periodo
#   cierre.notas_credito.total  # notas de crédito del periodo (positivo)
#   cierre.neto.total           # ventas − notas de crédito
#   cierre.dias                 # una fila por fecha de Honduras del periodo
#   cierre.ventas_por_tienda    # neto por tienda y día (Reportes::VentasPorTienda)
#
# Necesita el tenant fijado (lo fija EmpresaActiva en el request).
module Reportes
  class Cierre
    PERIODOS = { "dia" => "Cierre diario", "semana" => "Cierre semanal", "mes" => "Cierre mensual" }.freeze

    Dia = Data.define(:fecha, :ventas, :notas_credito) do
      def neto = ventas - notas_credito
    end

    attr_reader :periodo, :fecha, :rango, :tiendas

    def self.periodo_valido(periodo) = PERIODOS.key?(periodo.to_s) ? periodo.to_s : "dia"

    def initialize(periodo:, fecha:, tiendas:)
      @periodo = self.class.periodo_valido(periodo)
      @fecha = fecha
      @rango = Periodo.public_send(@periodo, fecha)
      @tiendas = tiendas
    end

    def titulo = PERIODOS.fetch(periodo)
    def fechas = Periodo.fechas(rango)

    def descripcion
      case periodo
      when "dia" then I18n.l(fechas.first, format: "%A %-d de %B de %Y").upcase_first
      when "semana" then "Semana del #{I18n.l(fechas.first, format: "%-d de %B")} al #{I18n.l(fechas.last, format: "%-d de %B de %Y")}"
      else I18n.l(fechas.first, format: "%B de %Y").upcase_first
      end
    end

    def ventas = @ventas ||= VentaDiaria.de_tiendas(tiendas).en_fechas(fechas).totales
    def notas_credito = @notas_credito ||= NotaCreditoDiaria.de_tiendas(tiendas).en_fechas(fechas).totales
    def neto = ventas - notas_credito

    # Recibos sin CAI emitidos hasta el fin del periodo que siguen pendientes de facturar: no suman, se informan.
    def recibos_pendientes = @recibos_pendientes ||= RecibosPendientes.de(tiendas: tiendas, hasta: rango.end)

    # Facturas 01 anuladas en el periodo (por fecha de emisión): no suman, se informan.
    def anuladas = @anuladas ||= Totales.de_facturas(facturas.factura.anulada)

    def ticket_promedio
      return 0 if ventas.documentos.zero?

      Rational(ventas.total, ventas.documentos).round
    end

    def dias
      @dias ||= begin
        ventas_por_fecha = VentaDiaria.de_tiendas(tiendas).en_fechas(fechas).totales_por_fecha
        notas_por_fecha = NotaCreditoDiaria.de_tiendas(tiendas).en_fechas(fechas).totales_por_fecha
        fechas.map do |dia|
          Dia.new(fecha: dia, ventas: ventas_por_fecha.fetch(dia) { Totales.cero },
                  notas_credito: notas_por_fecha.fetch(dia) { Totales.cero })
        end
      end
    end

    # Neto por tienda y día (filas = días, columnas = tiendas). Las tiendas en el orden del establecimiento.
    def ventas_por_tienda
      @ventas_por_tienda ||= VentasPorTienda.new(tiendas: tiendas.order(:establecimiento), fechas: fechas)
    end

    # La tabla por tienda solo se pinta si el reporte cubre más de una tienda.
    def varias_tiendas? = ventas_por_tienda.tiendas.size > 1

    # { "efectivo" => centavos, ... } de las facturas 01 emitidas del periodo.
    def cobros_por_forma = @cobros_por_forma ||= pagos_por_forma(facturas.factura.emitida)

    # Lo devuelto con notas de crédito 06 emitidas, por forma de pago.
    def devoluciones_por_forma = @devoluciones_por_forma ||= pagos_por_forma(facturas.nota_credito.emitida)

    def formas_de_pago
      Pago.formas.keys.map do |forma|
        cobrado = cobros_por_forma.fetch(forma, 0)
        devuelto = devoluciones_por_forma.fetch(forma, 0)
        { forma: forma, cobrado: cobrado, devuelto: devuelto, neto: cobrado - devuelto }
      end
    end

    # Turnos abiertos en el periodo (fecha de apertura en hora de Honduras), con su cuadre guardado.
    def turnos
      @turnos ||= CierreSesion.de_tiendas(tiendas).abiertas_en(fechas)
                              .includes(:caja, :tienda, :usuario).order(:abierta_at).to_a
    end

    def facturas = Factura.where(tienda_id: tiendas, created_at: rango)

    private
      def pagos_por_forma(documentos)
        Pago.where(factura_id: documentos.select(:id)).group(:forma).sum(:monto_centavos)
      end
  end
end
