require "prawn"
require "prawn/table"

# Base de los PDF de reportes (prawn + prawn-table): encabezado con la empresa, título, periodo y tienda;
# tablas con montos alineados a la derecha; número de página al pie. Las subclases definen #cuerpo(pdf).
# Fuente Helvetica (WinAnsi): los textos usan solo caracteres latinos (sin "−" tipográfico).
module Reportes
  module Pdf
    class Documento
      PRIMARIO = "4F46E5".freeze
      TENUE = "5B6782".freeze
      BORDE = "D5DCEB".freeze
      FONDO = "EEF2F9".freeze

      attr_reader :empresa, :titulo, :subtitulo, :tienda

      def initialize(empresa:, titulo:, subtitulo:, tienda:)
        @empresa = empresa
        @titulo = titulo
        @subtitulo = subtitulo
        @tienda = tienda
      end

      def render
        Prawn::Fonts::AFM.hide_m17n_warning = true
        pdf = Prawn::Document.new(page_size: "LETTER", margin: 40,
                                  info: { Title: "#{titulo} - #{subtitulo}", Creator: Rails.configuration.x.app_name.to_s })
        encabezado(pdf)
        cuerpo(pdf)
        pie(pdf)
        pdf.render
      end

      private
        def cuerpo(_pdf) = raise(NotImplementedError)

        def encabezado(pdf)
          pdf.text empresa.nombre_visible, size: 16, style: :bold
          pdf.text "#{empresa.razon_social} · RTN #{empresa.rtn}", size: 9, color: TENUE if empresa.rtn.present?
          pdf.move_down 8
          pdf.text titulo, size: 13, style: :bold, color: PRIMARIO
          pdf.text "#{subtitulo} · #{tienda}", size: 10, color: TENUE
          pdf.text "Generado el #{Formato.fecha_hora(Time.current)} (hora de Honduras)", size: 8, color: TENUE
          pdf.move_down 6
        end

        def seccion(pdf, texto)
          pdf.move_down 12
          pdf.text texto, size: 11, style: :bold
          pdf.move_down 4
        end

        # filas: arreglos de textos. derecha: índices de columnas con montos.
        def tabla(pdf, encabezados, filas, derecha: [], negrita_ultima: false)
          if filas.empty?
            pdf.text "Sin movimientos en el periodo.", size: 9, color: TENUE
            return
          end

          pdf.table([ encabezados, *filas ], header: true, width: pdf.bounds.width,
                    cell_style: { size: 9, border_color: BORDE, padding: [ 4, 6 ] }) do |t|
            t.row(0).font_style = :bold
            t.row(0).background_color = FONDO
            derecha.each { |columna| t.column(columna).align = :right }
            t.row(-1).font_style = :bold if negrita_ultima
          end
        end

        def pie(pdf)
          pdf.number_pages "Página <page> de <total>", at: [ pdf.bounds.right - 150, -10 ], width: 150, align: :right,
                                                       size: 8, color: TENUE
        end

        def dinero(centavos) = Dinero.lempiras(centavos)
    end
  end
end
