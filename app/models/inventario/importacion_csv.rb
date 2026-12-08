require "csv"

# Lectura del CSV de la importación de productos (frente importar-productos). Solo lee: no valida montos ni busca en
# la base (eso es Inventario::Importacion).
#
#   texto = Inventario::ImportacionCsv.texto(archivo_subido)  # UTF-8 sin BOM; ImportacionCsv::Error si no se puede leer
#   lectura = Inventario::ImportacionCsv.leer(texto)
#   lectura.filas        # => [Fila(numero: 2, valores: { "codigo" => "LL2055516", "precio" => "1,750.50", ... })]
#   lectura.ignoradas    # => ["color"]  columnas que no se conocen (se ignoran)
#   Inventario::ImportacionCsv.plantilla(bodega: "Bodega Centro")  # CSV de ejemplo para descargar
#
# - Separador coma o punto y coma (Excel en español guarda con ";"): se decide por la fila de encabezados, que no lleva
#   montos con coma de miles.
# - UTF-8 con o sin BOM (Excel "CSV UTF-8"). Un archivo que no es UTF-8 se lee como Windows-1252 (el "CSV" a secas de
#   Excel en Windows), para que "Categoría" no llegue rota.
# - Encabezados sin distinguir mayúsculas ni tildes ("Código", "MÍNIMO"); algunos sinónimos (stock, impuesto).
# - El número de fila es el de Excel: el encabezado es la 1. Las filas vacías (";;;;") se saltan.
module Inventario
  class ImportacionCsv
    # Error del archivo completo, con un mensaje en español para mostrar.
    class Error < StandardError; end

    Fila = Data.define(:numero, :valores, :columnas_de_mas)
    Lectura = Data.define(:filas, :ignoradas)

    COLUMNAS = %w[codigo nombre medida condicion categoria unidad precio costo isv minimo existencia bodega].freeze
    OBLIGATORIAS = %w[codigo nombre precio].freeze
    SINONIMOS = {
      "cod" => "codigo", "producto" => "nombre", "descripcion" => "nombre", "talla" => "medida", "estado" => "condicion",
      "precio_venta" => "precio", "costo_unitario" => "costo", "impuesto" => "isv", "tarifa" => "isv",
      "stock_minimo" => "minimo", "minima" => "minimo", "stock" => "existencia", "cantidad" => "existencia",
      "existencia_inicial" => "existencia", "almacen" => "bodega"
    }.freeze
    MAXIMO_FILAS = 2_000
    MAXIMO_BYTES = 2 * 1024 * 1024
    BOM = "﻿".freeze

    PLANTILLA_FILAS = [
      [ "LL2055516T", "Llanta 205/55R16 touring", "205/55R16", "nueva", "Llantas", "UND", "1,750.50", "1,200.00", "15", "4", "8" ],
      [ "LL1956515U", "Llanta 195/65R15 usada", "195/65R15", "usada", "Llantas usadas", "UND", "650.00", "400.00", "15", "0", "2" ]
    ].freeze

    class << self
      # Texto UTF-8 (sin BOM) de un archivo subido. ImportacionCsv::Error si no hay archivo, pesa demasiado o no se
      # puede leer como texto.
      def texto(archivo)
        raise Error, "Escoja el archivo CSV con los productos." unless archivo.respond_to?(:read) && archivo.respond_to?(:size)
        raise Error, "El archivo pesa más de 2 MB: divídalo en partes de hasta #{MAXIMO_FILAS.to_fs(:delimited)} filas." if archivo.size > MAXIMO_BYTES

        decodificar(archivo.read.to_s)
      end

      def decodificar(bytes)
        texto = bytes.dup.force_encoding(Encoding::UTF_8)
        texto = texto.encode(Encoding::UTF_8, Encoding::Windows_1252) unless texto.valid_encoding?
        raise Error, "El archivo no trae texto: guárdelo desde Excel como «CSV UTF-8»." if texto.include?("\u0000")

        texto.delete_prefix(BOM)
      rescue EncodingError
        raise Error, "No se pudo leer el archivo como texto: guárdelo desde Excel como «CSV UTF-8 (delimitado por comas)»."
      end

      def leer(texto)
        texto = texto.to_s
        raise Error, "El archivo está vacío." if texto.strip.empty?

        separador = separador(texto)
        filas = []
        encabezados = nil
        ignoradas = []
        numero = 0
        CSV.parse(texto, col_sep: separador) do |celdas|
          numero += 1
          if encabezados.nil?
            next if celdas.all? { |celda| celda.to_s.strip.empty? } # líneas vacías antes del encabezado

            encabezados, ignoradas = leer_encabezados(celdas)
            next
          end
          next if celdas.all? { |celda| celda.to_s.strip.empty? }
          raise Error, "El archivo trae más de #{MAXIMO_FILAS.to_fs(:delimited)} filas: divídalo en partes." if filas.size >= MAXIMO_FILAS

          filas << fila(numero, encabezados, celdas)
        end
        raise Error, "El archivo no trae filas de productos debajo del encabezado." if filas.empty?

        Lectura.new(filas: filas, ignoradas: ignoradas)
      rescue CSV::MalformedCSVError => error
        linea = error.message[/line (\d+)/, 1]
        raise Error, "El archivo no es un CSV válido#{" (cerca de la línea #{linea})" if linea}: revise las comillas."
      end

      # CSV de ejemplo con los encabezados y dos llantas. Con BOM, para que Excel muestre bien las tildes.
      def plantilla(bodega: nil)
        BOM + CSV.generate do |csv|
          csv << COLUMNAS
          PLANTILLA_FILAS.each_with_index { |fila, indice| csv << fila + [ (bodega.presence if indice.zero?) ] }
        end
      end

      private
        # La fila de encabezados no lleva montos: el separador es el que más aparece en ella.
        def separador(texto)
          encabezado = texto.each_line.find { |linea| linea.strip.present? }.to_s
          encabezado.count(";") > encabezado.count(",") ? ";" : ","
        end

        def leer_encabezados(celdas)
          nombres = celdas.map { |celda| normalizar_encabezado(celda) }
          conocidas = nombres.select { |nombre| COLUMNAS.include?(nombre) }
          repetidas = conocidas.tally.select { |_nombre, veces| veces > 1 }.keys
          raise Error, "La columna #{repetidas.first} aparece dos veces en el encabezado." if repetidas.any?

          faltan = OBLIGATORIAS - conocidas
          if faltan.any?
            raise Error, "Faltan columnas en el encabezado (la primera fila): #{faltan.join(", ")}. " \
                         "Descargue la plantilla para ver el formato."
          end

          ignoradas = celdas.zip(nombres).filter_map { |celda, nombre| celda.to_s.strip.presence unless COLUMNAS.include?(nombre) }
          [ nombres, ignoradas ]
        end

        def normalizar_encabezado(celda)
          nombre = I18n.transliterate(celda.to_s.delete_prefix(BOM).strip.downcase).gsub(/[^a-z0-9]+/, "_").gsub(/\A_+|_+\z/, "")
          SINONIMOS.fetch(nombre, nombre)
        end

        def fila(numero, encabezados, celdas)
          valores = {}
          encabezados.each_with_index do |nombre, indice|
            valores[nombre] = celdas[indice].to_s.strip if COLUMNAS.include?(nombre)
          end
          # Celdas con algo escrito a la derecha del encabezado: casi siempre un monto con coma de miles sin comillas.
          de_mas = celdas.drop(encabezados.size).any? { |celda| celda.to_s.strip.present? }
          Fila.new(numero: numero, valores: valores, columnas_de_mas: de_mas)
        end
    end
  end
end
