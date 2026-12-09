require "test_helper"
require "fugit"

# Los jobs de correo del frente correo-avisos están programados en producción (config/recurring.yml) a la hora de
# Honduras. Se lee el YAML y se interpreta el horario con Fugit, como lo hace Solid Queue.
class CorreoRecurrentesTest < ActiveSupport::TestCase
  test "avisos a las 7:00 y resumen a las 7:15, todos los días, hora de Tegucigalpa" do
    tareas = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/recurring.yml")).fetch("production")

    { "avisos_suscripcion" => [ AvisosSuscripcionJob, 7, 0 ], "resumen_plataforma" => [ ResumenPlataformaJob, 7, 15 ] }.each do |nombre, (clase, hora, minuto)|
      tarea = tareas.fetch(nombre)
      assert_equal clase, tarea.fetch("class").constantize
      cron = Fugit.parse(tarea.fetch("schedule"))
      assert_kind_of Fugit::Cron, cron, nombre
      assert_equal [ [ minuto ], [ hora ], nil, nil, nil ], [ cron.minutes, cron.hours, cron.monthdays, cron.months, cron.weekdays ], nombre
      assert_equal "America/Tegucigalpa", cron.timezone.name, nombre
    end
  end
end
