# Partida de apertura (Contabilidad::Apertura): lo que el sistema calcula al día de inicio, y el botón que crea o
# recalcula el borrador. El contador lo completa (caja, bancos, capital...) en la partida y la contabiliza ahí.
module Contabilidad
  class AperturaController < BaseController
    def show
      authorize [ :contabilidad, Partida ], :index?
      @apertura = Apertura.new(empresa_contable)
      @sugeridas = @apertura.sugeridas
    end

    def create
      authorize [ :contabilidad, Partida ], :create?
      partida = Apertura.new(empresa_contable).borrador!(usuario: Current.usuario)
      redirect_to contabilidad_partida_path(partida), notice: "Borrador de apertura listo: agregue caja, bancos, activos y capital, y contabilícelo."
    rescue Contabilidad::Error => error
      redirect_to contabilidad_apertura_path, alert: error.message
    end
  end
end
