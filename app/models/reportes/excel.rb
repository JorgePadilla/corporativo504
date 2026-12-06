# Ayudante de las plantillas .xlsx.axlsx (caxlsx_rails) del frente reportes: estilos, encabezado y filas.
# Los montos se escriben desde centavos INTEGER con Reportes::Formato.decimal ("1234.56") y formato
# "L #,##0.00"; el código no hace aritmética con float.
#
#   excel = Reportes::Excel.new(xlsx_package)
#   excel.hoja("Cierre", titulo: ["Pulpería", "Cierre diario", "Sábado 5 de diciembre"]) do |hoja|
#     excel.encabezado(hoja, ["Concepto", "Total"])
#     excel.fila(hoja, ["Facturas", excel.monto(123_456)])
#   end
module Reportes
  class Excel
    Monto = Data.define(:centavos)

    def initialize(paquete)
      @paquete = paquete
      estilos = paquete.workbook.styles
      @titulo = estilos.add_style(b: true, sz: 14)
      @subtitulo = estilos.add_style(sz: 10, fg_color: "5B6782")
      @encabezado = estilos.add_style(b: true, bg_color: "EEF2F9", border: { style: :thin, color: "D5DCEB" })
      @negrita = estilos.add_style(b: true)
      @dinero = estilos.add_style(format_code: "\"L\" #,##0.00")
      @dinero_negrita = estilos.add_style(format_code: "\"L\" #,##0.00", b: true)
    end

    def monto(centavos) = centavos.nil? ? nil : Monto.new(centavos)

    def hoja(nombre, titulo: [])
      @paquete.workbook.add_worksheet(name: nombre.to_s[0, 31]) do |hoja|
        titulo.each_with_index { |linea, i| hoja.add_row [ linea ], style: (i.zero? ? @titulo : @subtitulo) }
        hoja.add_row [] if titulo.any?
        yield hoja
      end
    end

    def seccion(hoja, texto)
      hoja.add_row []
      hoja.add_row [ texto ], style: @negrita
    end

    def encabezado(hoja, columnas) = hoja.add_row(columnas, style: @encabezado)

    def fila(hoja, valores, negrita: false)
      hoja.add_row valores.map { |v| v.is_a?(Monto) ? Formato.decimal(v.centavos) : v },
                   types: valores.map { |v| tipo(v) },
                   style: valores.map { |v| v.is_a?(Monto) ? (negrita ? @dinero_negrita : @dinero) : (@negrita if negrita) }
    end

    private
      def tipo(valor)
        case valor
        when Monto then :float
        when Integer then :integer
        else :string
        end
      end
  end
end
