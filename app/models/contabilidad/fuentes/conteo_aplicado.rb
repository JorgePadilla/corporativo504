# Conteo físico aplicado: cada diferencia es un ajuste de kardex con la referencia CONTEO-<id>. Lo que sobra entra al
# inventario contra "sobrantes de inventario"; lo que falta es una pérdida de inventario.
module Contabilidad
  module Fuentes
    class ConteoAplicado < Base
      def evento = "aplicacion"
      def alcance = ::ConteoInventario.where(estado: "aplicado").includes(bodega: :tienda)
      def columna_fecha = :aplicado_at

      def asiento(conteo)
        kardex = kardex_sin_contabilizar.where(referencia: conteo.referencia, tipo: "ajuste").order(:id).to_a
        sobrantes, faltantes = kardex.partition { |m| m.cantidad_milesimas.positive? }
        { fecha: fecha_de(conteo.aplicado_at), tienda: conteo.bodega.tienda, kardex: kardex,
          concepto: "Conteo físico #{conteo.referencia} · #{conteo.bodega.nombre}",
          lineas: lineas_de_inventario(sobrantes, contra: :sobrantes_inventario) +
                  lineas_de_inventario(faltantes, contra: :perdidas_inventario) }
      end
    end
  end
end
