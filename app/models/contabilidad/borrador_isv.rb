# Borrador de la declaración mensual del ISV (formulario 201 del SAR) de la empresa: el débito fiscal de las ventas del mes
# menos el crédito fiscal de las facturas de compra y gasto con CAI, menos el saldo a favor del mes anterior. Es un
# borrador para el contador: la casilla exacta del formulario se valida con el contador o el SAR (docs/DECISIONES.md).
#
#   borrador = Contabilidad::BorradorIsv.new(empresa, Date.new(2026, 12, 1))
#   borrador.debito_15 / debito_18 / credito / saldo_favor_anterior / resultado   (centavos; resultado < 0 = saldo a favor)
#   borrador.presentar!(usuario:)   # guarda la DeclaracionIsv (una por mes)
#
# Débito: facturas emitidas en el mes − anuladas en el mes − notas de crédito (mismo criterio que el cuadre: una anulación
# de otro mes resta en el mes en que se anuló).
module Contabilidad
  class BorradorIsv
    attr_reader :empresa, :mes

    def initialize(empresa, fecha)
      @empresa = empresa
      @mes = fecha.beginning_of_month
    end

    def rango = @rango ||= Reportes::Periodo.mes(mes)

    def debito_15 = @debito_15 ||= neto(:isv15_centavos)
    def debito_18 = @debito_18 ||= neto(:isv18_centavos)
    def debito = debito_15 + debito_18

    def documentos_con_credito
      @documentos_con_credito ||= DocumentoProveedor.vigentes.comprobante_factura_cai.where(de_apertura: false)
                                                   .del_mes(mes).order(:fecha_documento, :id).to_a
    end

    def credito = @credito ||= documentos_con_credito.sum(&:credito_fiscal_centavos)

    def declaracion_anterior = DeclaracionIsv.del(mes.prev_month)
    def saldo_favor_anterior = declaracion_anterior&.saldo_a_favor_centavos.to_i
    def resultado = debito - credito - saldo_favor_anterior
    def a_pagar = [ resultado, 0 ].max
    def saldo_a_favor = [ -resultado, 0 ].max
    def vence = mes.next_month + 9 # Ley del ISV Art. 11: dentro de los primeros diez días del mes siguiente

    def presentada = DeclaracionIsv.del(mes)

    def presentar!(usuario:)
      raise Error, "La declaración de #{I18n.l(mes, format: "%B %Y")} ya está presentada." if presentada
      raise Error, "El mes aún no termina." if mes.end_of_month >= Reportes::Periodo.hoy

      DeclaracionIsv.create!(anio: mes.year, mes: mes.month, debito_15_centavos: debito_15, debito_18_centavos: debito_18,
                             credito_centavos: credito, saldo_favor_anterior_centavos: saldo_favor_anterior,
                             resultado_centavos: resultado, presentada_at: Time.current, usuario: usuario,
                             detalle: { "documentos_con_credito" => documentos_con_credito.map(&:id), "ventas" => resumen_ventas })
    end

    def resumen_ventas
      { "emitidas" => suma(:factura, :created_at), "anuladas" => suma(:factura, :anulada_at),
        "notas_credito" => suma(:nota_credito, :created_at) - suma(:nota_credito, :anulada_at) }
    end

    private
      def facturas(tipo) = ::Factura.where(tipo_documento: CaiRango::TIPOS_DOCUMENTO.fetch(tipo))
      def suma(tipo, columna, montos = %i[isv15_centavos isv18_centavos]) = montos.sum { |m| facturas(tipo).where(columna => rango).sum(m) }

      def neto(columna)
        suma(:factura, :created_at, [ columna ]) - suma(:factura, :anulada_at, [ columna ]) -
          (suma(:nota_credito, :created_at, [ columna ]) - suma(:nota_credito, :anulada_at, [ columna ]))
      end
  end
end
