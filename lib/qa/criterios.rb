require "yaml"

# Revisa test/criterios.yml contra la tabla de criterios de docs/PLAN.md (bin/rails qa:criterios).
#
#   revision = Qa::Criterios.new(Rails.root)
#   revision.errores    # => [] si todo cuadra
#   revision.filas      # filas de test/criterios.yml
#
# Reglas:
#   - cada fila del plan está en criterios.yml una sola vez (ni falta, ni sobra, ni se repite)
#   - dueño, estado y etiqueta válidos; toda fila trae su ruta de prueba
#   - un criterio `cumplido` apunta a un archivo de prueba que existe (test/..._test.rb)
#   - un criterio `cumplido` con `etiqueta` llama solo_qa_final! con esa etiqueta (corre solo con bin/qa --final)
module Qa
  class Criterios
    DUENOS = %w[fundacion fiscal pos caja inventario admin reportes ui].freeze
    ESTADOS = %w[pendiente cumplido].freeze
    ETIQUETAS = %w[concurrencia rendimiento respaldo].freeze
    ENCABEZADO = "| Área | Qué se prueba | Criterio de aprobación |".freeze

    attr_reader :filas, :errores

    def initialize(raiz, plan: "docs/PLAN.md", criterios: "test/criterios.yml")
      @raiz = raiz.to_s
      @filas = Array(YAML.load_file(File.join(@raiz, criterios)))
      @errores = []
      revisar(del_plan(File.read(File.join(@raiz, plan))))
    end

    def pendientes = filas.select { |fila| fila["estado"] == "pendiente" }

    private
      def del_plan(texto)
        lineas = texto.lines.map(&:strip)
        inicio = lineas.index(ENCABEZADO) or raise ArgumentError, "No encontré la tabla de criterios en docs/PLAN.md"
        lineas.drop(inicio + 2).take_while { |linea| linea.start_with?("|") }.map do |linea|
          area, que, criterio = linea.delete_prefix("|").delete_suffix("|").split("|").map(&:strip)
          "#{area}: #{que} → #{criterio}"
        end
      end

      def revisar(del_plan)
        nombres = filas.map { |fila| fila["criterio"] }
        (del_plan - nombres).each { |criterio| errores << "Falta en test/criterios.yml: #{criterio}" }
        (nombres - del_plan).each { |criterio| errores << "No está en docs/PLAN.md: #{criterio}" }
        nombres.tally.select { |_criterio, veces| veces > 1 }.each do |criterio, veces|
          errores << "Fila repetida #{veces} veces en test/criterios.yml: #{criterio}"
        end
        filas.each { |fila| revisar_fila(fila) }
      end

      def revisar_fila(fila)
        nombre = fila["criterio"].to_s.truncate(70)
        prueba = fila["prueba"].to_s
        errores << "#{nombre}: dueño inválido (#{fila["dueño"].inspect})" unless DUENOS.include?(fila["dueño"])
        errores << "#{nombre}: estado inválido (#{fila["estado"].inspect})" unless ESTADOS.include?(fila["estado"])
        errores << "#{nombre}: etiqueta inválida (#{fila["etiqueta"].inspect})" if fila.key?("etiqueta") && !ETIQUETAS.include?(fila["etiqueta"])
        errores << "#{nombre}: falta la ruta de la prueba" if prueba.empty?
        return unless fila["estado"] == "cumplido" && !prueba.empty?

        unless prueba.start_with?("test/") && prueba.end_with?("_test.rb")
          return errores << "#{nombre}: la prueba debe ser un archivo test/..._test.rb (es #{prueba})"
        end

        archivo = File.join(@raiz, prueba)
        return errores << "#{nombre}: cumplido, pero no existe el archivo #{prueba}" unless File.file?(archivo)
        return unless ETIQUETAS.include?(fila["etiqueta"])

        unless File.read(archivo).match?(/solo_qa_final!\s*\(?\s*:#{fila["etiqueta"]}\b/)
          errores << "#{nombre}: #{prueba} no llama solo_qa_final! :#{fila["etiqueta"]} (etiqueta #{fila["etiqueta"]})"
        end
      end
  end
end
