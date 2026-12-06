# Tabla de datos.
#   <%= render TablaComponent.new(filas: @productos, vacio: "No hay productos.") do |t| %>
#     <% t.columna("Código") { |p| p.codigo } %>
#     <% t.columna("Precio", alinear: :derecha) { |p| lempiras(p.precio_centavos) } %>
#   <% end %>
# Las columnas se declaran en el bloque; la celda es lo que devuelve el bloque de cada columna.
class TablaComponent < ApplicationComponent
  Columna = Data.define(:titulo, :alinear, :bloque)
  ALINEACION = { izquierda: "text-left", derecha: "text-right cifra", centro: "text-center" }.freeze

  attr_reader :columnas, :filas

  def initialize(filas:, vacio: "No hay datos.", id: nil)
    @filas = filas
    @vacio = vacio
    @id = id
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
end
