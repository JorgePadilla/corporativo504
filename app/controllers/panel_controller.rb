# Panel (placeholder hasta que el frente de reportes lo construya).
class PanelController < ApplicationController
  def show
    authorize :navegacion, :panel?
  end
end
