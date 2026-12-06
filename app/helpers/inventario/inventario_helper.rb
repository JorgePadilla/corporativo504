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

  # Productos activos para los formularios de movimientos: "Arroz Progreso 1 lb · 7421000000017 (UND)".
  def inventario_opciones_productos(seleccionado)
    opciones = Producto.activos.ordenados.pluck(:nombre, :codigo, :unidad, :id).map do |nombre, codigo, unidad, id|
      [ "#{nombre} · #{codigo} (#{unidad})", id ]
    end
    options_for_select(opciones, seleccionado)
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
