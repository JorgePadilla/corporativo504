# Meses contables de la empresa con su estado y cuántas partidas tienen. Cerrar (Contabilidad::CierreMes) corre el
# barrido, exige que todo cuadre, ajusta la valuación, numera las partidas y guarda el cuadre; reabrir es del admin.
module Contabilidad
  class PeriodosController < BaseController
    before_action :cargar_periodo, only: %i[cerrar reabrir]

    def index
      authorize [ :contabilidad, PeriodoContable ]
      @periodos = PeriodoContable.en_orden.reverse_order.to_a
      @conteos = Partida.group(:ejercicio, Arel.sql("CAST(strftime('%m', fecha) AS INTEGER)"), :estado).count
    end

    def cerrar
      authorize [ :contabilidad, @periodo ]
      CierreMes.new(@periodo, usuario: Current.usuario).cerrar!
      redirect_to contabilidad_periodos_path, notice: "#{@periodo.nombre} cerrado: partidas numeradas y cuadre guardado."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_cuadre_path(periodo_id: @periodo.id), alert: error.message
    end

    def reabrir
      authorize [ :contabilidad, @periodo ]
      CierreMes.new(@periodo, usuario: Current.usuario).reabrir!(motivo: params[:motivo])
      redirect_to contabilidad_periodos_path, notice: "#{@periodo.nombre} reabierto."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_periodos_path, alert: error.message
    end

    private
      def cargar_periodo = @periodo = PeriodoContable.find(params[:id])
  end
end
