# Ayudantes de las vistas de compras (frente compras). Nombres con el prefijo compras_ para no pisar a otros frentes.
module Inventario::ComprasHelper
  # Ícono de clip (la compra tiene la foto de la factura del proveedor).
  def compras_icono_foto
    tag.span(class: "inline-flex text-primario", title: "Con foto de la factura", role: "img", aria: { label: "Con foto" },
             data: { foto: true }) do
      tag.svg(xmlns: "http://www.w3.org/2000/svg", viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": "2",
              "stroke-linecap": "round", "stroke-linejoin": "round", class: "h-5 w-5", "aria-hidden": true) do
        tag.path(d: "m21.44 11.05-9.19 9.19a6 6 0 0 1-8.49-8.49l8.57-8.57A4 4 0 1 1 18 8.84l-8.59 8.57a2 2 0 0 1-2.83-2.83l8.49-8.48")
      end
    end
  end

  # Proveedor de una compra como texto: "PR01 · Distribuidora del Norte" si es un proveedor registrado (el código de hoy
  # y el nombre con el que se registró la compra), o solo el nombre escrito (compras sin proveedor registrado).
  def compras_proveedor(compra)
    codigo = compra.proveedor_registrado&.codigo
    codigo ? "#{codigo} · #{compra.proveedor}" : compra.proveedor
  end

  # Subtotal de una línea ya registrada: cantidad × costo / 1000, medio centavo hacia arriba (igual que el total).
  def compras_subtotal(movimiento)
    (movimiento.cantidad_milesimas * movimiento.costo_unit_centavos + Cantidad::ESCALA / 2) / Cantidad::ESCALA
  end
end
