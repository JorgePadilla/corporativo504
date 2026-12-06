# Tareas de QA de la fundación (pasos de bin/qa, ver config/ci.rb).
#
# bin/rails qa:criterios — test/criterios.yml contra la tabla de criterios de docs/PLAN.md (ver Qa::Criterios):
#   filas completas y sin repetir, valores válidos, cada criterio cumplido con su archivo test/..._test.rb y,
#   si tiene etiqueta, con solo_qa_final! de esa etiqueta.
# bin/rails qa:tenant — salidas del tenant sin anotar en app/ (ver Qa::EscapesTenant).
# Las dos fallan (exit 1) si algo no cuadra.
namespace :qa do
  desc "Verifica que cada criterio de aprobación de docs/PLAN.md tenga su prueba (test/criterios.yml)"
  task criterios: :environment do
    revision = Qa::Criterios.new(Rails.root)
    filas = revision.filas
    pendientes = revision.pendientes
    puts "Criterios: #{filas.size} · cumplidos: #{filas.size - pendientes.size} · pendientes: #{pendientes.size}"
    pendientes.group_by { |f| f["dueño"] }.sort.each { |dueño, lista| puts "  pendientes de #{dueño}: #{lista.size}" }

    if revision.errores.any?
      warn revision.errores.map { |e| "  ✗ #{e}" }.join("\n")
      abort "qa:criterios falló (#{revision.errores.size} problema(s))"
    end
  end

  desc "Falla si app/ usa unscoped, rewhere(empresa_id), unscope(where: :empresa_id) o without_tenant sin anotar"
  task tenant: :environment do
    escapes = Qa::EscapesTenant.revisar(Rails.root.join("app"))
    if escapes.any?
      warn escapes.map { |e| "  ✗ #{e}" }.join("\n")
      abort "qa:tenant falló: #{escapes.size} salida(s) del tenant sin `# sin_tenant: <motivo>` al final de la línea"
    end
    puts "Salidas del tenant: todas anotadas con # sin_tenant: <motivo>"
  end
end
