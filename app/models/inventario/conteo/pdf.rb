# PDF del reporte de diferencias de un conteo (Inventario::Conteo::Diferencias), con la base de los PDF de reportes
# (Reportes::Pdf::Documento: encabezado de la empresa, tablas, número de página y texto apto para la Helvetica).
module Inventario
  module Conteo
    class Pdf < Reportes::Pdf::Documento
      def initialize(diferencias, **encabezado)
        super(**encabezado)
        @diferencias = diferencias
      end

      private
        def cuerpo(pdf)
          d = @diferencias
          seccion pdf, "Resumen"
          tabla pdf, [ "Concepto", "Valor" ], [
            [ "Productos en el reporte", d.filas.size ],
            [ "Sobrantes (#{d.sobrantes.size})", dinero(d.valor_sobrante) ],
            [ "Faltantes (#{d.faltantes.size})", dinero(d.valor_faltante) ],
            [ "Neto", dinero(d.valor_neto) ]
          ], derecha: [ 1 ], negrita_ultima: true
          if d.ventas_durante.positive?
            pdf.move_down 6
            parrafo pdf, "Aviso: hubo #{d.ventas_durante} ventas en la bodega mientras se contaba; " \
                         "pueden explicar algunas diferencias.", size: 9, color: "B45309"
          end

          seccion pdf, "Por producto"
          if d.filas.empty?
            parrafo pdf, "No hay productos con estos filtros.", size: 9, color: TENUE
          else
            tabla pdf, [ "Código", "Producto", "Medida", "Contado", "Sistema", "Diferencia", "Valor" ],
                  d.filas.map { |f| fila(f) }, derecha: [ 3, 4, 5, 6 ]
          end
        end

        def fila(f)
          unidad = f.producto.unidad
          [ f.producto.codigo, f.producto.nombre, f.producto.medida.to_s, Cantidad.formatear(f.contado, unidad: unidad),
            f.sistema.nil? ? "-" : Cantidad.formatear(f.sistema, unidad: unidad),
            f.diferencia.nil? ? "-" : Cantidad.formatear(f.diferencia, unidad: unidad),
            f.valor_centavos.nil? ? "-" : dinero(f.valor_centavos) ]
        end
    end
  end
end
