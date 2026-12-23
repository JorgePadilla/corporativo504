# Ayudantes de vista de la pantalla de venta y cotizaciones (frente pos). Están en app/models/pos/ (carpeta del frente
# según docs/CONTRATOS.md) y Pos::BaseController los declara con `helper Pos::VentaHelper`.
module Pos::VentaHelper
  ISV_ETIQUETAS = { "exento" => "Exento", "g15" => "ISV 15%", "g18" => "ISV 18%" }.freeze
  # Clases literales (Tailwind solo genera las que ve escritas completas).
  ISV_TONOS = {
    "exento" => "bg-acento-suave text-cyan-700",
    "g15" => "bg-primario-suave text-indigo-700",
    "g18" => "bg-amber-100 text-aviso"
  }.freeze

  # Lo que el carrito (Stimulus pos--venta) necesita de un producto. `cantidad` y `descuento` son textos.
  def linea_de_carrito(producto, cantidad: nil, descuento: "")
    { id: producto.id, nombre: producto.nombre, codigo: producto.codigo, precio: producto.precio_centavos,
      unidad: producto.unidad, isv: producto.tipo_isv, cantidad: cantidad, descuento: descuento }
  end

  # Parámetros de acción de Stimulus para la tarjeta del producto (data-pos--venta-*-param).
  def parametros_de_tarjeta(producto)
    { pos__venta_id_param: producto.id, pos__venta_nombre_param: producto.nombre,
      pos__venta_codigo_param: producto.codigo, pos__venta_precio_param: producto.precio_centavos,
      pos__venta_unidad_param: producto.unidad, pos__venta_isv_param: producto.tipo_isv }
  end

  def por_libra?(producto) = producto.unidad.to_s.upcase != "UND"

  def precio_de_tarjeta(producto)
    por_libra?(producto) ? "#{lempiras(producto.precio_centavos)}/#{producto.unidad.downcase}" : lempiras(producto.precio_centavos)
  end

  # Un servicio no lleva stock: "Servicio" en lugar de "Sin stock".
  def existencia_de_tarjeta(producto, existencias)
    return tag.span("Servicio", class: "text-xs font-medium text-cyan-800") if producto.servicio?

    stock = existencias.fetch(producto.id, 0)
    texto = stock.positive? ? "Stock #{cantidad(stock)}" : "Sin stock"
    tag.span(texto, class: stock.positive? ? "text-xs text-tenue" : "text-xs font-medium text-aviso")
  end

  def badge_estado_cotizacion(cotizacion)
    case cotizacion.estado_visible
    when "abierta"
      render BadgeComponent.new(tono: :primario, punto: true).with_content("Vigente")
    when "vencida"
      render BadgeComponent.new(tono: :aviso).with_content("Vencida")
    when "facturada"
      render BadgeComponent.new(tono: :exito, punto: true).with_content("Facturada")
    else
      render BadgeComponent.new(tono: :neutro).with_content("Cancelada")
    end
  end

  def badge_estado_recibo(recibo)
    case recibo.estado
    when "pendiente" then render BadgeComponent.new(tono: :aviso, punto: true).with_content("Pendiente de facturar")
    when "facturado" then render BadgeComponent.new(tono: :exito, punto: true).with_content("Facturado")
    else render BadgeComponent.new(tono: :neutro).with_content("Anulado")
    end
  end

  def fecha_hora_pos(momento) = momento&.in_time_zone(Reportes::Periodo::ZONA)&.strftime("%d/%m/%Y %H:%M")

  # Rutas de otros frentes (docs/CONTRATOS.md): nil mientras no existan en la rama.
  def ruta_imprimir_factura(factura) = (fiscal_imprimir_factura_path(factura) if respond_to?(:fiscal_imprimir_factura_path))
  def ruta_ver_factura(factura) = (fiscal_factura_path(factura) if factura && respond_to?(:fiscal_factura_path) && policy(factura).show?)
  def ruta_abrir_caja(caja) = (caja_abrir_path(caja) if respond_to?(:caja_abrir_path))
  def ruta_cierre_caja(sesion) = (caja_cierre_path(sesion) if respond_to?(:caja_cierre_path))
end
