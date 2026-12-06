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

    # Texto pequeño: el verde oscuro (AA sobre blanco), no text-exito (solo texto grande o íconos).
    render_inline(MoneyComponent.new(centavos: 500, signo: true))
    assert_selector "span.text-emerald-700", text: "L 5.00"
    assert_no_selector "span.text-exito"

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
    assert_selector "td img[data-ilustracion=document-folders]" # estado vacío con la ilustración de Flowbite

    render_inline(TablaComponent.new(filas: [], vacio: "Nada.", ilustracion: false)) { |t| t.columna("Código", &:codigo) }
    assert_no_selector "td img"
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

  # --- Tema Vidrio Claro (frente ui): lo agregado no cambia la interfaz congelada. ---

  test "Badge vivo pone el punto y lo hace latir; sin vivo no late" do
    render_inline(BadgeComponent.new(tono: :exito, vivo: true).with_content("Caja abierta"))
    assert_selector "span.bg-exito-suave", text: "Caja abierta"
    assert_selector "span.bg-exito.rounded-full.animate-latido"

    render_inline(BadgeComponent.new(tono: :exito, punto: true).with_content("Caja abierta"))
    assert_selector "span.bg-exito.rounded-full"
    assert_no_selector ".animate-latido"
  end

  test "EstadoVacio usa la ilustración de Flowbite por defecto, otra a pedido o ninguna" do
    render_inline(EstadoVacioComponent.new(titulo: "Sin productos"))
    assert_selector "[role=status] img[data-ilustracion='document-folders'][alt=''][aria-hidden=true]"
    assert_selector "img.animate-flota[src*='ilustraciones/document-folders']"

    render_inline(EstadoVacioComponent.new(titulo: "Acceso denegado", ilustracion: :candado))
    assert_selector "img[data-ilustracion='password-lock-key']"

    render_inline(EstadoVacioComponent.new(titulo: "X", ilustracion: :desconocida))
    assert_selector "img[data-ilustracion='document-folders']"

    render_inline(EstadoVacioComponent.new(titulo: "Sin dibujo", ilustracion: false))
    assert_selector "[role=status] h2", text: "Sin dibujo"
    assert_no_selector "img"
  end

  test "las ilustraciones existen, vienen de Flowbite con su aviso MIT y no traen scripts" do
    carpeta = Rails.root.join("app/assets/images")
    licencia = carpeta.join("ilustraciones/LICENSE.md").read
    assert_match "MIT License", licencia
    assert_match "Copyright (c) 2025 Themesberg", licencia

    EstadoVacioComponent::ILUSTRACIONES.each_value do |ruta|
      svg = carpeta.join(ruta).read
      assert_match "flowbite-illustrations", svg, "#{ruta} sin aviso de origen"
      assert_match "MIT", svg, "#{ruta} sin aviso de licencia"
      assert_no_match(/<script|javascript:|\son[a-z]+=/i, svg, "#{ruta} trae código")
      assert_no_match(/#2563eb/i, svg, "#{ruta} conserva el azul de Flowbite (no es Vidrio Claro)")
    end
  end

  test "Flash: el alert entra con sacudida e ícono; el notice con entrada suave" do
    render_inline(FlashComponent.new(flash: ActionDispatch::Flash::FlashHash.new(notice: "Guardado", alert: "Correo o contraseña incorrectos.")))

    assert_selector "#alert.animate-sacude[role=alert]", text: "Correo o contraseña incorrectos."
    assert_selector "#notice.animate-entra[role=status]", text: "Guardado"
    assert_selector "#alert svg[aria-hidden=true]"
  end

  test "KpiCard lleva halo del tono" do
    render_inline(KpiCardComponent.new(titulo: "Ventas", valor: "L 1.00", tono: :exito))

    assert_selector "span.bg-exito"
    assert_selector "span.blur-2xl[aria-hidden=true]"
  end

  test "Confirmación con palomita animada, detalle, contenido y acciones" do
    render_inline(ConfirmacionComponent.new(titulo: "Venta lista", detalle: "Factura 000-001-01-00004127")) do |c|
      c.with_acciones { "<a href='/nueva'>Nueva venta</a>".html_safe }
      "L 85.50"
    end

    assert_selector "[role=status].animate-anillo h2", text: "Venta lista"
    assert_text "Factura 000-001-01-00004127"
    assert_text "L 85.50"
    assert_selector "svg path.trazo.stroke-exito"
    assert_selector "a[href='/nueva']", text: "Nueva venta"

    render_inline(ConfirmacionComponent.new(titulo: "Caja cerrada", tono: :primario))
    assert_selector "path.trazo.stroke-primario"
    assert_no_selector "a"
  end
end
