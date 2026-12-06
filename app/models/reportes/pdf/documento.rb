require "prawn"
require "prawn/table"

# Base de los PDF de reportes (prawn + prawn-table): encabezado con la empresa, título, periodo y tienda;
# tablas con montos alineados a la derecha; número de página al pie. Las subclases definen #cuerpo(pdf).
# Fuente Helvetica integrada (WinAnsi / Windows-1252): todo texto pasa por Documento.winansi, que conserva los
# acentos del español, translitera lo demás ("Nguyễn" → "Nguyen") y quita emoji; así un nombre de empresa, tienda,
# caja o cajero con caracteres fuera de ese juego no tumba el PDF (Prawn::Errors::IncompatibleStringEncoding).
module Reportes
  module Pdf
    class Documento
      PRIMARIO = "4F46E5".freeze
      TENUE = "5B6782".freeze
      BORDE = "D5DCEB".freeze
      FONDO = "EEF2F9".freeze

      WINANSI = Encoding::Windows_1252
      # Signos sin equivalente por descomposición Unicode que sí tienen uno en WinAnsi.
      EQUIVALENTES = { "−" => "-", "‐" => "-", "‑" => "-", "‒" => "-", "―" => "-", "⁄" => "/" }.freeze
      # Símbolos (emoji, modificadores de tono), formato (ZWJ) y marcas (selectores de variante): se quitan.
      SE_QUITA = /\A[\p{So}\p{Sk}\p{Cf}\p{Mn}\p{Cs}\p{Co}]+\z/

      # Texto apto para la Helvetica integrada de Prawn, en UTF-8.
      #   Documento.winansi("Pulpería La Bendición 🙏") # => "Pulpería La Bendición"
      #   Documento.winansi("Nguyễn Thị Lan")           # => "Nguyen Thi Lan"
      #   Documento.winansi("李")                        # => "?"
      def self.winansi(valor)
        texto = valor.to_s.scrub("?").unicode_normalize(:nfc)
        texto.encode(WINANSI, fallback: ->(caracter) { sustituto(caracter) }).encode(Encoding::UTF_8)
             .gsub(/ {2,}/, " ").strip
      end

      def self.sustituto(caracter)
        return EQUIVALENTES[caracter] if EQUIVALENTES.key?(caracter)

        base = caracter.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "")
        return base.encode(WINANSI) if base != caracter && !base.empty? && base.encode(WINANSI).valid_encoding?
        return "" if caracter.match?(SE_QUITA)

        "?"
      rescue EncodingError # la descomposición tampoco cabe en WinAnsi
        caracter.match?(SE_QUITA) ? "" : "?"
      end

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
                                  info: { Title: texto("#{titulo} - #{subtitulo}"),
                                          Creator: texto(Rails.configuration.x.app_name) })
        encabezado(pdf)
        cuerpo(pdf)
        pie(pdf)
        pdf.render
      end

      private
        def cuerpo(_pdf) = raise(NotImplementedError)

        def encabezado(pdf)
          parrafo pdf, empresa.nombre_visible, size: 16, style: :bold
          parrafo pdf, "#{empresa.razon_social} · RTN #{empresa.rtn}", size: 9, color: TENUE if empresa.rtn.present?
          pdf.move_down 8
          parrafo pdf, titulo, size: 13, style: :bold, color: PRIMARIO
          parrafo pdf, "#{subtitulo} · #{tienda}", size: 10, color: TENUE
          parrafo pdf, "Generado el #{Formato.fecha_hora(Time.current)} (hora de Honduras)", size: 8, color: TENUE
          pdf.move_down 6
        end

        def seccion(pdf, texto)
          pdf.move_down 12
          parrafo pdf, texto, size: 11, style: :bold
          pdf.move_down 4
        end

        # Único punto por donde el texto llega a pdf.text.
        def parrafo(pdf, valor, **opciones) = pdf.text(texto(valor), **opciones)

        def texto(valor) = Documento.winansi(valor)

        # filas: arreglos de textos. derecha: índices de columnas con montos.
        def tabla(pdf, encabezados, filas, derecha: [], negrita_ultima: false)
          if filas.empty?
            parrafo pdf, "Sin movimientos en el periodo.", size: 9, color: TENUE
            return
          end

          celdas = [ encabezados, *filas ].map { |fila| fila.map { |celda| texto(celda) } }
          pdf.table(celdas, header: true, width: pdf.bounds.width,
                    cell_style: { size: 9, border_color: BORDE, padding: [ 4, 6 ] }) do |t|
            t.row(0).font_style = :bold
            t.row(0).background_color = FONDO
            derecha.each { |columna| t.column(columna).align = :right }
            t.row(-1).font_style = :bold if negrita_ultima
          end
        end

        def pie(pdf)
          pdf.number_pages texto("Página <page> de <total>"), at: [ pdf.bounds.right - 150, -10 ], width: 150, align: :right,
                                                       size: 8, color: TENUE
        end

        def dinero(centavos) = Dinero.lempiras(centavos)
    end
  end
end
