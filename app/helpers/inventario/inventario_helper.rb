# Ayudantes de las vistas del frente inventario.
module Inventario::InventarioHelper
  TONOS_ESTADO = { agotado: :error, bajo_minimo: :aviso, disponible: :exito }.freeze
  TONOS_ISV = { "g15" => :primario, "g18" => :acento, "exento" => :neutro }.freeze

  # Píldora "Agotado" / "Bajo mínimo" / "Disponible" (misma regla que Existencia#bajo_minimo?).
  def inventario_estado_existencia(cantidad_milesimas, minimo_milesimas)
    estado = Existencia::Stock.estado(cantidad_milesimas, minimo_milesimas)
    render BadgeComponent.new(tono: TONOS_ESTADO.fetch(estado), punto: true).with_content(t("inventario.estados.#{estado}"))
  end

  def inventario_etiqueta_isv(tipo_isv)
    render BadgeComponent.new(tono: TONOS_ISV.fetch(tipo_isv.to_s, :neutro)).with_content(t("inventario.isv.#{tipo_isv}"))
  end

  def inventario_opciones_isv = Producto.tipo_isvs.keys.map { |tipo| [ t("inventario.isv.#{tipo}"), tipo ] }

  # Tope del selector de producto de compras, ajustes y traslados: con 5,000 productos el formulario pesaba ~400 KB.
  LIMITE_OPCIONES_PRODUCTOS = 100

  # Productos activos con stock (sin servicios) para los formularios de movimientos: "Arroz Progreso 1 lb · 7421000000017 (UND)". Solo los que
  # coinciden con `buscar` (código o nombre), hasta LIMITE_OPCIONES_PRODUCTOS, más el ya escogido. Si `buscar` es el
  # código exacto de un producto (el escáner) y no hay otro escogido, queda escogido.
  def inventario_opciones_productos(seleccionado, buscar: params[:buscar])
    texto = buscar.is_a?(String) ? buscar.strip : ""
    activos = Producto.activos.con_stock # un servicio no se compra, ni se ajusta, ni se traslada
    productos = activos.buscar(texto).ordenados.limit(LIMITE_OPCIONES_PRODUCTOS).to_a
    seleccionado = seleccionado.presence || Producto.por_codigo(texto)&.id
    if seleccionado.present? && productos.none? { |producto| producto.id == seleccionado.to_s.to_i }
      productos.unshift(*activos.where(id: seleccionado.to_s.to_i))
    end
    opciones = productos.map { |p| [ p.opcion_movimiento, p.id ] }
    options_for_select(opciones, seleccionado)
  end

  # data-* del formulario con el escáner (Stimulus inventario--escaner, junto a los controladores que ya tenga).
  # modo: "lineas" (compras, consumos) o "una" (ajustes, traslados). El enlace para crear un código desconocido
  # solo a quien puede crear productos.
  def inventario_datos_escaner(modo, controladores: [])
    datos = { controller: [ *controladores, "inventario--escaner" ].join(" "),
              "inventario--escaner-url-value": por_codigo_inventario_productos_path,
              "inventario--escaner-modo-value": modo }
    datos["inventario--escaner-crear-url-value"] = new_inventario_producto_path if policy(Producto).create?
    datos
  end

  def inventario_opciones_bodegas(bodegas, seleccionada)
    options_for_select(bodegas.map { |bodega| [ bodega.nombre_con_tienda, bodega.id ] }, seleccionada)
  end

  # Errores de un formulario (modelo o formulario de movimiento) arriba del formulario.
  def inventario_errores(objeto)
    return if objeto.errors.empty?

    tag.div(class: "animate-entra rounded-xl border border-red-200 bg-error-suave px-4 py-3 text-sm text-error",
            role: "alert", id: "errores") do
      safe_join([
        tag.p("Revise lo siguiente:", class: "font-semibold"),
        tag.ul(class: "mt-1 list-disc pl-5") { safe_join(objeto.errors.full_messages.map { |mensaje| tag.li(mensaje) }) }
      ])
    end
  end

  # Clase del campo con borde rojo si tiene error.
  def inventario_clase_campo(objeto, *atributos)
    con_error = atributos.any? { |atributo| objeto.errors[atributo].any? }
    con_error ? "campo border-error" : "campo"
  end
end
