# Estado vacío ("no hay productos", "en construcción").
#   render EstadoVacioComponent.new(titulo: "Sin productos", descripcion: "Agregue el primero.") do |c|
#     c.with_accion { link_to "Nuevo producto", ..., class: "boton-primario" }
#   end
# ilustracion: (opcional) una de ILUSTRACIONES (Flowbite, MIT, en app/assets/images/ilustraciones/);
#   por defecto :carpetas. false = sin ilustración.
class EstadoVacioComponent < ApplicationComponent
  ILUSTRACIONES = {
    carpetas: "ilustraciones/document-folders.svg",
    candado: "ilustraciones/password-lock-key.svg",
    tienda: "ilustraciones/store-discount-open.svg",
    no_encontrado: "ilustraciones/404-not-found-shopping.svg",
    error: "ilustraciones/laptop-server-error.svg"
  }.freeze

  renders_one :accion

  def initialize(titulo:, descripcion: nil, ilustracion: :carpetas)
    @titulo = titulo
    @descripcion = descripcion
    @ilustracion = ilustracion == false ? nil : ILUSTRACIONES.fetch(ilustracion&.to_sym, ILUSTRACIONES[:carpetas])
  end

  def ilustracion
    return unless @ilustracion

    helpers.image_tag(@ilustracion, alt: "", "aria-hidden": true, class: "animate-flota relative h-32 w-auto max-w-[14rem]",
                                    data: { ilustracion: File.basename(@ilustracion, ".svg") })
  end
end
