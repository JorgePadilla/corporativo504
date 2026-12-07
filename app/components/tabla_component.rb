# Tabla de datos.
#   <%= render TablaComponent.new(filas: @productos, vacio: "No hay productos.") do |t| %>
#     <% t.columna("Código") { |p| p.codigo } %>
#     <% t.columna("Precio", alinear: :derecha) { |p| lempiras(p.precio_centavos) } %>
#   <% end %>
# Las columnas se declaran en el bloque; la celda es lo que devuelve el bloque de cada columna.
# Sin filas pinta `vacio` con una ilustración pequeña de Flowbite (ilustracion: una de
# EstadoVacioComponent::ILUSTRACIONES, por defecto :carpetas; false = solo el texto).
class TablaComponent < ApplicationComponent
  Columna = Data.define(:titulo, :alinear, :bloque)
  ALINEACION = { izquierda: "text-left", derecha: "text-right cifra", centro: "text-center" }.freeze

  attr_reader :columnas, :filas

  def initialize(filas:, vacio: "No hay datos.", id: nil, ilustracion: :carpetas)
    @filas = filas
    @vacio = vacio
    @id = id
    @ilustracion = ilustracion == false ? nil : EstadoVacioComponent::ILUSTRACIONES.fetch(ilustracion.to_sym, EstadoVacioComponent::ILUSTRACIONES[:carpetas])
    @columnas = []
  end

  def columna(titulo, alinear: :izquierda, &bloque)
    @columnas << Columna.new(titulo: titulo, alinear: ALINEACION.fetch(alinear), bloque: bloque)
    nil
  end

  def before_render
    content # ejecuta el bloque, que declara las columnas
  end

  def celda(columna, fila) = helpers.capture(fila, &columna.bloque)

  def ilustracion_vacia
    return unless @ilustracion

    helpers.image_tag(@ilustracion, alt: "", "aria-hidden": true, class: "mx-auto mb-3 h-20 w-auto opacity-90",
                                    data: { ilustracion: File.basename(@ilustracion, ".svg") })
  end
end
