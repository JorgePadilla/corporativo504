# Reporte de diferencias de un conteo cerrado (o aplicado): por producto, lo contado, lo del sistema al cerrar, la
# diferencia (contado − sistema: + sobrante, − faltante) y su valor al costo promedio actual del producto
# (productos.costo_centavos; redondeo medio hacia arriba). Filtros: medida y "solo con diferencia".
# Lo usan la pantalla, el Excel y el PDF.
#
#   d = Inventario::Conteo::Diferencias.new(conteo, medida: "205/55R16", solo_con_diferencia: true)
#   d.filas            # [Fila(producto, contado, sistema, diferencia, valor_centavos)]
#   d.valor_faltante   # centavos (negativo)
#   d.ventas_durante   # ventas de la bodega entre que se abrió y se cerró el conteo
module Inventario
  module Conteo
    class Diferencias
      Fila = Data.define(:linea, :producto, :contado, :sistema, :diferencia, :valor_centavos) do
        def sobrante? = diferencia.to_i.positive?
        def faltante? = diferencia.to_i.negative?
        def con_diferencia? = sobrante? || faltante?
      end

      attr_reader :conteo, :medida, :solo_con_diferencia

      def initialize(conteo, medida: nil, solo_con_diferencia: false)
        @conteo = conteo
        @medida = medida.is_a?(String) && medidas.include?(medida) ? medida : nil
        @solo_con_diferencia = ActiveModel::Type::Boolean.new.cast(solo_con_diferencia) == true
      end

      # Medidas de los productos del conteo (para el filtro).
      def medidas
        @medidas ||= Producto.where(id: conteo.lineas.select(:producto_id)).where.not(medida: nil)
                             .distinct.order(:medida).pluck(:medida)
      end

      def filtrado? = medida.present? || solo_con_diferencia

      def filas
        @filas ||= begin
          lineas = conteo.lineas.joins(:producto).includes(:producto).order("productos.nombre", "productos.id")
          lineas = lineas.where(productos: { medida: medida }) if medida
          if solo_con_diferencia
            lineas = lineas.where.not(sistema_milesimas: nil)
                           .where("conteo_lineas.contado_milesimas <> conteo_lineas.sistema_milesimas")
          end
          lineas.map { |linea| fila(linea) }
        end
      end

      def sobrantes = filas.select(&:sobrante?)
      def faltantes = filas.select(&:faltante?)
      def con_diferencia = filas.select(&:con_diferencia?)

      def valor_sobrante = sobrantes.sum(&:valor_centavos)
      def valor_faltante = faltantes.sum(&:valor_centavos)
      def valor_neto = valor_sobrante + valor_faltante

      # { "venta" => 3, "compra" => 1 } de los movimientos de la bodega mientras el conteo estuvo abierto (los ajustes
      # del propio conteo llegan después de cerrar). Una venta durante el conteo puede explicar una diferencia.
      def movimientos_durante
        @movimientos_durante ||= begin
          fin = conteo.cerrado_at
          if fin.nil?
            {}
          else
            MovimientoInventario.where(bodega_id: conteo.bodega_id, created_at: conteo.created_at..fin).group(:tipo).count
          end
        end
      end

      def ventas_durante = movimientos_durante.fetch("venta", 0)

      private
        def fila(linea)
          diferencia = linea.diferencia_milesimas
          valor = diferencia && Rational(diferencia * linea.producto.costo_centavos, Cantidad::ESCALA).round(half: :up)
          Fila.new(linea: linea, producto: linea.producto, contado: linea.contado_milesimas,
                   sistema: linea.sistema_milesimas, diferencia: diferencia, valor_centavos: valor)
        end
    end
  end
end
