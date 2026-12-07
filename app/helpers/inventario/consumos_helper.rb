# Ayudantes de las vistas de órdenes de consumo (frente consumo). Nombres con prefijo consumo_ para no pisar los de
# otro frente (Rails incluye todos los helpers en todas las vistas).
module Inventario::ConsumosHelper
  # Tope de productos en el selector de cada fila (el catálogo de una clínica es corto; uno de 5,000 no cabe en cada fila).
  LIMITE_PRODUCTOS_CONSUMO = 300

  # [[texto, id]] de los productos activos que llevan stock (no servicios), más los ya escogidos en las filas.
  # Se calcula una vez y se reusa en todas las filas y en la plantilla.
  def consumo_productos(escogidos = [])
    con_stock = Producto.activos.con_stock
    productos = con_stock.ordenados.limit(LIMITE_PRODUCTOS_CONSUMO).to_a
    ids = escogidos.map(&:to_s).grep(/\A\d{1,18}\z/).map(&:to_i) - productos.map(&:id)
    productos.concat(con_stock.where(id: ids).to_a) if ids.any?
    productos.map { |producto| [ "#{producto.nombre} · #{producto.codigo} (#{producto.unidad})", producto.id ] }
  end

  def consumo_hay_mas_productos? = Producto.activos.con_stock.count > LIMITE_PRODUCTOS_CONSUMO

  # Costo de una línea: |cantidad| × costo unitario, redondeado medio hacia arriba.
  def consumo_costo_linea(movimiento)
    OrdenConsumo.centavos_de(movimiento.cantidad_milesimas.abs * movimiento.costo_unit_centavos)
  end

  # Clase del campo de una fila con borde rojo si tiene error.
  def consumo_clase_campo(linea, atributo) = linea.errors[atributo].any? ? "campo border-error" : "campo"

  # Píldora del estado de la existencia, con "En negativo" aparte de "Agotado".
  def consumo_estado_existencia(cantidad_milesimas, minimo_milesimas)
    if cantidad_milesimas.to_i.negative?
      render BadgeComponent.new(tono: :error, punto: true).with_content(t("inventario.consumos.en_negativo"))
    else
      inventario_estado_existencia(cantidad_milesimas, minimo_milesimas)
    end
  end
end
