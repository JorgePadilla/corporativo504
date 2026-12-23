# Inicio del módulo de contabilidad: estado del módulo (desde cuándo se contabiliza, si está pausado).
module Contabilidad
  class PanelController < BaseController
    def show
      authorize [ :contabilidad, :panel ], :show?
    end
  end
end
