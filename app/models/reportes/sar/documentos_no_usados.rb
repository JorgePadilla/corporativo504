# Aviso de documentos no usados (Art. 42 del Reglamento de Facturación): rangos CAI vencidos o dados de baja que
# dejaron números sin usar, con el rango sin usar EXACTO. Se notifica al SAR en los primeros 10 días hábiles del mes
# siguiente. Un número está usado si hay un documento con ese número en el rango (emitido o anulado: la anulación
# conserva el número). La tabla facturas es el libro: el último número usado es el mayor del rango.
#
#   aviso = Reportes::Sar::DocumentosNoUsados.new(tiendas: Current.tiendas_permitidas)
#   aviso.filas.first.rango_sin_usar   # => "001-001-01-00000004 al 001-001-01-00001000"
module Reportes
  module Sar
    class DocumentosNoUsados
      SEPARADOR = "|".freeze
      FIN_DE_LINEA = "\r\n".freeze
      ENCABEZADO = %w[TIPO_DOCUMENTO CAI ESTABLECIMIENTO PUNTO_EMISION RANGO_AUTORIZADO_INICIAL RANGO_AUTORIZADO_FINAL
                      FECHA_LIMITE MOTIVO NO_USADO_INICIAL NO_USADO_FINAL CANTIDAD].freeze
      TIPOS = { "factura" => "Factura", "nota_credito" => "Nota de crédito", "nota_debito" => "Nota de débito" }.freeze

      Fila = Data.define(:cai_rango, :motivo, :desde, :hasta) do
        def caja = cai_rango.caja
        def identificador = caja.identificador(cai_rango.tipo_documento)
        def numero(correlativo) = format("%s-%08d", identificador, correlativo)
        def cantidad = hasta - desde + 1
        def rango_sin_usar = "#{numero(desde)} al #{numero(hasta)}"
        def rango_autorizado = "#{numero(cai_rango.rango_inicial)} al #{numero(cai_rango.rango_final)}"
        def codigo_documento = CaiRango.tipo_documentos.fetch(cai_rango.tipo_documento)
        def tipo_documento = TIPOS.fetch(cai_rango.tipo_documento)
      end

      attr_reader :tiendas, :hoy

      def initialize(tiendas:, hoy: Periodo.hoy)
        @tiendas = tiendas
        @hoy = hoy
      end

      def filas
        @filas ||= begin
          rangos = CaiRango.joins(:caja).where(cajas: { tienda_id: tiendas })
                           .where("cai_rangos.fecha_limite < ? OR cai_rangos.activo = ?", hoy, false)
                           .includes(caja: :tienda).order(:fecha_limite, :id).to_a
          ultimos = Factura.where(cai_rango_id: rangos.map(&:id)).group(:cai_rango_id).maximum(:numero)

          rangos.filter_map do |rango|
            usado = ultimos[rango.id].to_s.split("-").last.to_i
            desde = [ usado, rango.rango_inicial - 1 ].max + 1
            next if desde > rango.rango_final

            Fila.new(cai_rango: rango, motivo: motivo(rango), desde: desde, hasta: rango.rango_final)
          end
        end
      end

      def total_sin_usar = filas.sum(&:cantidad)

      def contenido
        lineas = filas.map do |fila|
          rango = fila.cai_rango
          [ fila.codigo_documento, rango.cai, rango.caja.tienda.establecimiento, rango.caja.punto_emision,
            fila.numero(rango.rango_inicial), fila.numero(rango.rango_final), Formato.fecha(rango.fecha_limite),
            Formato.campo(fila.motivo), fila.numero(fila.desde), fila.numero(fila.hasta), fila.cantidad ]
        end
        [ ENCABEZADO, *lineas ].map { |campos| campos.join(SEPARADOR) }.join(FIN_DE_LINEA) + FIN_DE_LINEA
      end

      def nombre_archivo = "SAR-Art42-documentos-no-usados-#{hoy.strftime("%Y-%m-%d")}.txt"

      private
        def motivo(rango)
          return "Dado de baja" unless rango.activo?

          "Vencido el #{Formato.fecha(rango.fecha_limite)}"
        end
    end
  end
end
