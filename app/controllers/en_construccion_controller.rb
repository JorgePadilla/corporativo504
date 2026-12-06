# Página "En construcción" que usan las rutas de relleno de cada frente (config/routes/<frente>.rb).
# Cada frente reemplaza su ruta de relleno por las suyas; este controlador no se edita.
class EnConstruccionController < ApplicationController
  FRENTES = %w[pos caja inventario fiscal reportes admin plataforma].freeze

  permitir_sin_empresa if: -> { params[:frente] == "plataforma" }

  def show
    @frente = FRENTES.find { |f| f == params[:frente] } or raise ActionController::RoutingError, "Frente desconocido"
    authorize :navegacion, :"#{@frente}?"
  end
end
