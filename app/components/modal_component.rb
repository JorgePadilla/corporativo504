# Modal de Flowbite (markup + JS de Flowbite, sin plugin de Tailwind).
#   <%= tag.button "Abrir", class: "boton-primario", data: ModalComponent.disparador("cobro") %>
#   <%= render ModalComponent.new(id: "cobro", titulo: "Cobrar") do |m| %>
#     <% m.with_pie { tag.button "Cerrar", class: "boton-secundario", data: ModalComponent.cerrar("cobro") } %>
#     ...contenido...
#   <% end %>
class ModalComponent < ApplicationComponent
  renders_one :pie

  def self.disparador(id) = { modal_target: id, modal_toggle: id }
  def self.cerrar(id) = { modal_hide: id }

  def initialize(id:, titulo:)
    @id = id
    @titulo = titulo
  end
end
