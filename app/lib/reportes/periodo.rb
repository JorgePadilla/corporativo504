# Periodos de reporte en hora de Honduras (America/Tegucigalpa, UTC-6), devueltos como rangos
# UTC con fin EXCLUSIVO, listos para where(created_at: rango). La semana va de lunes a domingo.
#
#   Reportes::Periodo.dia(Date.new(2026, 12, 5))
#   # => 2026-12-05 06:00:00 UTC...2026-12-06 06:00:00 UTC
#   Reportes::Periodo.semana(fecha)   # lunes 00:00 a lunes siguiente 00:00 (hora de Honduras)
#   Reportes::Periodo.mes(fecha)      # día 1 00:00 al día 1 del mes siguiente
#   Reportes::Periodo.fechas(rango)   # => Date range (inclusivo) para consultar las vistas por fecha
#
# fecha: Date (o algo con to_date). Sin fecha: hoy en Honduras.
module Reportes
  module Periodo
    ZONA = "America/Tegucigalpa"

    module_function

    def dia(fecha = hoy) = rango(fecha.to_date, fecha.to_date + 1)

    def semana(fecha = hoy)
      lunes = fecha.to_date.beginning_of_week(:monday)
      rango(lunes, lunes + 7)
    end

    def mes(fecha = hoy)
      primero = fecha.to_date.beginning_of_month
      rango(primero, primero.next_month)
    end

    # Fechas de Honduras que cubre un rango devuelto por dia/semana/mes.
    def fechas(rango)
      zona = ActiveSupport::TimeZone[ZONA]
      rango.begin.in_time_zone(zona).to_date..(rango.end.in_time_zone(zona).to_date - 1)
    end

    def hoy = Time.now.in_time_zone(ZONA).to_date

    def rango(desde, hasta)
      zona = ActiveSupport::TimeZone[ZONA]
      zona.local(desde.year, desde.month, desde.day).utc...zona.local(hasta.year, hasta.month, hasta.day).utc
    end
    private_class_method :rango
  end
end
