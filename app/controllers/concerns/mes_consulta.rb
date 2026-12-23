# El mes que consulta una pantalla por mes (contabilidad: Libro de Compras, ISV, Libro de Ventas): ?mes=AAAA-MM; por
# omisión, el de hoy (hora de Honduras).
module MesConsulta
  extend ActiveSupport::Concern

  included do
    helper_method :mes_consulta
  end

  private
    def mes_consulta
      @mes_consulta ||= begin
        Date.strptime(params[:mes].to_s, "%Y-%m")
      rescue ArgumentError, TypeError
        Reportes::Periodo.hoy.beginning_of_month
      end
    end
end
