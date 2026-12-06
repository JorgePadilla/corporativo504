# bin/rails qa:criterios — revisa test/criterios.yml contra la tabla de criterios de docs/PLAN.md.
#   - cada fila del plan está en criterios.yml (y no sobra ninguna)
#   - cada criterio no pendiente tiene su archivo de prueba
#   - campos y valores válidos
# Falla (exit 1) si algo no cuadra; informa cuántos criterios siguen pendientes.
namespace :qa do
  desc "Verifica que cada criterio de aprobación de docs/PLAN.md tenga su prueba (test/criterios.yml)"
  task :criterios do
    require "yaml"

    raiz = File.expand_path("../..", __dir__)
    dueños = %w[fundacion fiscal pos caja inventario admin reportes ui]
    estados = %w[pendiente cumplido]
    etiquetas = %w[concurrencia rendimiento respaldo]

    plan = File.read(File.join(raiz, "docs/PLAN.md")).lines.map(&:strip)
    inicio = plan.index("| Área | Qué se prueba | Criterio de aprobación |") or abort "No encontré la tabla de criterios en docs/PLAN.md"
    del_plan = plan.drop(inicio + 2).take_while { |linea| linea.start_with?("|") }.map do |linea|
      area, que, criterio = linea.delete_prefix("|").delete_suffix("|").split("|").map(&:strip)
      "#{area}: #{que} → #{criterio}"
    end

    filas = YAML.load_file(File.join(raiz, "test/criterios.yml"))
    errores = []

    (del_plan - filas.map { |f| f["criterio"] }).each { |c| errores << "Falta en test/criterios.yml: #{c}" }
    (filas.map { |f| f["criterio"] } - del_plan).each { |c| errores << "No está en docs/PLAN.md: #{c}" }

    filas.each do |fila|
      nombre = fila["criterio"].to_s.truncate(70)
      errores << "#{nombre}: dueño inválido (#{fila["dueño"].inspect})" unless dueños.include?(fila["dueño"])
      errores << "#{nombre}: estado inválido (#{fila["estado"].inspect})" unless estados.include?(fila["estado"])
      errores << "#{nombre}: etiqueta inválida" if fila["etiqueta"] && !etiquetas.include?(fila["etiqueta"])
      errores << "#{nombre}: falta la ruta de la prueba" if fila["prueba"].to_s.empty?
      next if fila["estado"] == "pendiente"

      errores << "#{nombre}: no existe #{fila["prueba"]}" unless File.exist?(File.join(raiz, fila["prueba"].to_s))
    end

    pendientes = filas.select { |f| f["estado"] == "pendiente" }
    puts "Criterios: #{filas.size} · cumplidos: #{filas.size - pendientes.size} · pendientes: #{pendientes.size}"
    pendientes.group_by { |f| f["dueño"] }.sort.each { |dueño, lista| puts "  pendientes de #{dueño}: #{lista.size}" }

    if errores.any?
      warn errores.map { |e| "  ✗ #{e}" }.join("\n")
      abort "qa:criterios falló (#{errores.size} problema(s))"
    end
  end
end
