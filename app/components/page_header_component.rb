# Encabezado de página.
#   render PageHeaderComponent.new(titulo: "Productos", subtitulo: "40 activos") do |c|
#     c.with_acciones { link_to "Nuevo", new_producto_path, class: "boton-primario" }
#   end
class PageHeaderComponent < ApplicationComponent
  renders_one :acciones

  def initialize(titulo:, subtitulo: nil)
    @titulo = titulo
    @subtitulo = subtitulo
  end

  def call
    tag.header(class: "animate-entra flex flex-wrap items-center justify-between gap-3") do
      safe_join([
        tag.div do
          safe_join([ tag.h1(@titulo, class: "font-display text-2xl font-bold text-texto"),
                      (tag.p(@subtitulo, class: "mt-1 text-tenue") if @subtitulo) ].compact)
        end,
        (tag.div(acciones, class: "flex flex-wrap gap-2") if acciones?)
      ].compact)
    end
  end
end
