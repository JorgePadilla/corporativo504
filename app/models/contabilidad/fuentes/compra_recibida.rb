# Compra de inventario (Inventario::Compra): lo que entró al kardex (compra_id) entra al inventario de la tienda contra
# "compras recibidas por facturar", hasta que el contador registre la factura del proveedor (fase 5).
module Contabilidad
  module Fuentes
    class CompraRecibida < Base
      def evento = "recepcion"
      def alcance = ::Compra.includes(bodega: :tienda)

      def asiento(compra)
        kardex = kardex_sin_contabilizar.where(compra_id: compra.id).order(:id).to_a
        { fecha: fecha_de(compra.created_at), tienda: compra.bodega.tienda, kardex: kardex,
          concepto: [ "Compra a #{compra.proveedor}", compra.referencia.presence ].compact.join(" · ").truncate(400),
          lineas: lineas_de_inventario(kardex, contra: :compras_por_facturar) }
      end
    end
  end
end
