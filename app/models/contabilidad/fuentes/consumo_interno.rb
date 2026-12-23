# Orden de consumo interno: lo que salió del kardex (orden_consumo_id) es un costo de consumo interno contra el inventario.
module Contabilidad
  module Fuentes
    class ConsumoInterno < Base
      def evento = "consumo"
      def alcance = ::OrdenConsumo.includes(bodega: :tienda)

      def asiento(orden)
        kardex = kardex_sin_contabilizar.where(orden_consumo_id: orden.id).order(:id).to_a
        { fecha: fecha_de(orden.created_at), tienda: orden.bodega.tienda, kardex: kardex,
          concepto: "Consumo interno #{orden.referencia}#{" · #{orden.nota}" if orden.nota.present?}".truncate(400),
          lineas: lineas_de_inventario(kardex, contra: :consumo_interno) }
      end
    end
  end
end
