# Estado vacío ("no hay productos", "en construcción").
#   render EstadoVacioComponent.new(titulo: "Sin productos", descripcion: "Agregue el primero.") do |c|
#     c.with_accion { link_to "Nuevo producto", ..., class: "boton-primario" }
#   end
# La ilustración por defecto es propia (SVG simple); las de Flowbite se agregarán cuando se confirme su licencia.
class EstadoVacioComponent < ApplicationComponent
  renders_one :accion

  def initialize(titulo:, descripcion: nil)
    @titulo = titulo
    @descripcion = descripcion
  end
end
