# Inicio del módulo de contabilidad: estado del módulo, la contabilización automática (pendientes, errores, "Contabilizar
# ahora"), la apertura, el mes de hoy (partidas, borradores) y accesos a los libros y al cuadre.
module Contabilidad
  class PanelController < BaseController
    def show
      authorize [ :contabilidad, :panel ], :show?
      @mes = Reportes::Periodo.hoy.beginning_of_month
      @periodo = PeriodoContable.de(@mes)
      @partidas_mes = Partida.contabilizadas.entre(@mes, @mes.end_of_month).count
      @borradores = Partida.estado_borrador.count
      @lista_errores = ErrorContabilizacion.abiertos.order(updated_at: :desc).limit(10).to_a
      @errores = ErrorContabilizacion.abiertos.count
      @pendientes = Barrido.new(empresa_contable).pendientes
      @apertura = Apertura.new(empresa_contable).contabilizada
      @balanza = Balanza.new(desde: empresa_contable.contabilidad_desde, hasta: Reportes::Periodo.hoy)
    end
  end
end
