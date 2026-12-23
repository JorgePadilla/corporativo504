# Meses contables de la empresa con su estado y cuántas partidas tienen. Cerrar el mes es de la fase 2.
module Contabilidad
  class PeriodosController < BaseController
    def index
      authorize [ :contabilidad, PeriodoContable ]
      @periodos = PeriodoContable.en_orden.reverse_order.to_a
      @conteos = Partida.group(:ejercicio, Arel.sql("CAST(strftime('%m', fecha) AS INTEGER)"), :estado).count
    end
  end
end
