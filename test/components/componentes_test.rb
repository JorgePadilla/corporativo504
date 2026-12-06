require "test_helper"

class ComponentesTest < ViewComponent::TestCase
  test "Badge con tono y punto" do
    render_inline(BadgeComponent.new(tono: :exito, punto: true).with_content("Caja abierta"))

    assert_selector "span.bg-exito-suave", text: "Caja abierta"
    assert_selector "span.bg-exito.rounded-full"
  end

  test "Badge con tono desconocido cae a neutro" do
    render_inline(BadgeComponent.new(tono: :morado).with_content("X"))

    assert_selector "span.bg-fondo", text: "X"
  end

  test "Money formatea centavos y colorea el signo" do
    render_inline(MoneyComponent.new(centavos: 123_456))
    assert_selector "span.cifra", text: "L 1,234.56"

    render_inline(MoneyComponent.new(centavos: -500, signo: true))
    assert_selector "span.text-error", text: "-L 5.00"

    render_inline(MoneyComponent.new(centavos: nil))
    assert_text "—"
  end

  test "KpiCard" do
    render_inline(KpiCardComponent.new(titulo: "Ventas de hoy", valor: "L 12,340.00", detalle: "32 facturas", tono: :acento))

    assert_text "Ventas de hoy"
    assert_selector "p.font-display", text: "L 12,340.00"
    assert_text "32 facturas"
    assert_selector "span.bg-acento"
  end

  test "PageHeader con acciones" do
    render_inline(PageHeaderComponent.new(titulo: "Productos", subtitulo: "40 activos")) do |c|
      c.with_acciones { "<a href='/nuevo'>Nuevo</a>".html_safe }
    end

    assert_selector "h1", text: "Productos"
    assert_text "40 activos"
    assert_selector "a[href='/nuevo']", text: "Nuevo"
  end

  test "EstadoVacio con acción" do
    render_inline(EstadoVacioComponent.new(titulo: "Sin productos", descripcion: "Agregue el primero.")) do |c|
      c.with_accion { "<a href='/x'>Nuevo producto</a>".html_safe }
    end

    assert_selector "[role=status] h2", text: "Sin productos"
    assert_text "Agregue el primero."
    assert_selector "a", text: "Nuevo producto"
  end

  test "Flash muestra notice y alert" do
    render_inline(FlashComponent.new(flash: ActionDispatch::Flash::FlashHash.new(notice: "Guardado", alert: "Error")))

    assert_selector "#notice[role=status]", text: "Guardado"
    assert_selector "#alert[role=alert]", text: "Error"
  end

  test "Flash vacío no pinta nada" do
    render_inline(FlashComponent.new(flash: ActionDispatch::Flash::FlashHash.new))

    assert_no_selector "#flash"
  end

  test "Tabla con columnas, alineación y estado vacío" do
    Fila = Struct.new(:codigo, :precio)
    componente = TablaComponent.new(filas: [ Fila.new("A1", 2_150), Fila.new("B2", 3_000) ], id: "productos")
    render_inline(componente) do |t|
      t.columna("Código", &:codigo)
      t.columna("Precio", alinear: :derecha) { |fila| Dinero.lempiras(fila.precio) }
    end

    assert_selector "#productos th", count: 2
    assert_selector "tbody tr", count: 2
    assert_selector "td.text-right", text: "L 21.50"

    render_inline(TablaComponent.new(filas: [], vacio: "No hay productos.")) { |t| t.columna("Código", &:codigo) }
    assert_selector "td", text: "No hay productos."
  end

  test "Modal de Flowbite" do
    render_inline(ModalComponent.new(id: "cobro", titulo: "Cobrar")) do |m|
      m.with_pie { "<button>Listo</button>".html_safe }
      "Contenido del cobro"
    end

    assert_selector "#cobro[aria-hidden=true].hidden"
    assert_selector "#cobro-titulo", text: "Cobrar"
    assert_text "Contenido del cobro"
    assert_selector "button[data-modal-hide=cobro]"
    assert_equal({ modal_target: "cobro", modal_toggle: "cobro" }, ModalComponent.disparador("cobro"))
  end
end
