# "Que todo cuadre": las verificaciones del mes (Contabilidad::Conciliacion) para toda la empresa o una tienda. Un mes
# cerrado muestra también el cuadre que se guardó al cerrarlo.
module Contabilidad
  class CuadreController < BaseController
    def show
      authorize [ :contabilidad, :libro ], :show?
      @periodos = PeriodoContable.en_orden.reverse_order.to_a
      @periodo = @periodos.find { |p| p.id.to_s == params[:periodo_id].to_s } || PeriodoContable.de(Reportes::Periodo.hoy) || @periodos.first
      return if @periodo.nil?

      @conciliacion = Conciliacion.new(@periodo, tienda: tienda_filtro)
      @cierre = CierreMes.new(@periodo, usuario: Current.usuario) if @periodo.estado_abierto?
    end
  end
end
