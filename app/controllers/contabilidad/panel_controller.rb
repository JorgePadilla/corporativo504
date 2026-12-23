# Inicio del módulo de contabilidad: estado del módulo, el mes de hoy (partidas, borradores) y accesos a los libros.
module Contabilidad
  class PanelController < BaseController
    def show
      authorize [ :contabilidad, :panel ], :show?
      @mes = Reportes::Periodo.hoy.beginning_of_month
      @periodo = PeriodoContable.de(@mes)
      @partidas_mes = Partida.contabilizadas.entre(@mes, @mes.end_of_month).count
      @borradores = Partida.estado_borrador.count
      @errores = ErrorContabilizacion.abiertos.count
      @balanza = Balanza.new(desde: empresa_contable.contabilidad_desde, hasta: Reportes::Periodo.hoy)
    end
  end
end
