# Archivo de texto de los documentos fiscales del periodo para el SAR (Art. 53 num. 5 del Reglamento de Facturación).
# Una línea por documento (facturas 01, notas de crédito 06 y de débito 07), emitido o anulado: un documento anulado
# conserva su número y se informa como ANULADA (Art. 41). Campos separados con "|", montos en lempiras con punto
# decimal ("1234.56"), fechas dd/mm/aaaa en hora de Honduras. Primera línea: encabezado. Fin de línea CRLF.
#
#   Reportes::Sar::ArchivoFacturas.new(rango: Reportes::Periodo.mes(fecha), tiendas:).contenido
module Reportes
  module Sar
    class ArchivoFacturas
      SEPARADOR = "|".freeze
      FIN_DE_LINEA = "\r\n".freeze
      ENCABEZADO = %w[FECHA TIPO_DOCUMENTO NUMERO CAI ESTADO RTN_CLIENTE NOMBRE_CLIENTE IDENTIDAD_CLIENTE
                      EXENTO EXONERADO GRAVADO_15 GRAVADO_18 ISV_15 ISV_18 DESCUENTOS TOTAL
                      DOCUMENTO_REFERENCIA].freeze
      MONTOS = %i[subtotal_exento_centavos subtotal_exonerado_centavos subtotal_g15_centavos subtotal_g18_centavos
                  isv15_centavos isv18_centavos descuento_centavos total_centavos].freeze

      attr_reader :rango, :tiendas

      def initialize(rango:, tiendas:)
        @rango = rango
        @tiendas = tiendas
      end

      def documentos
        @documentos ||= Factura.where(tienda_id: tiendas, created_at: rango)
                               .includes(:cai_rango, :factura_referencia).order(:tipo_documento, :numero).to_a
      end

      def lineas = [ ENCABEZADO, *documentos.map { |documento| linea(documento) } ]

      def contenido = lineas.map { |campos| campos.join(SEPARADOR) }.join(FIN_DE_LINEA) + FIN_DE_LINEA

      def nombre_archivo(fecha) = "SAR-Art53-documentos-#{fecha.strftime("%Y-%m")}.txt"

      private
        def linea(documento)
          [
            Formato.fecha(documento.created_at.in_time_zone(Periodo::ZONA).to_date),
            CaiRango.tipo_documentos.fetch(documento.tipo_documento),
            documento.numero,
            documento.cai_rango.cai,
            documento.estado.upcase,
            Formato.campo(documento.cliente_rtn),
            Formato.campo(documento.cliente_nombre),
            Formato.campo(documento.cliente_identidad),
            *MONTOS.map { |columna| Formato.decimal(documento.public_send(columna)) },
            referencia(documento)
          ]
        end

        # Número del documento que modifica la nota. Si está fuera del sistema (factura_referencia_id NULL,
        # docs/CONTRATOS.md) se toma de la referencia guardada en el documento de invoicehn.
        def referencia(documento)
          documento.factura_referencia&.numero || documento.documento&.dig("reference", "correlative").to_s
        end
    end
  end
end
