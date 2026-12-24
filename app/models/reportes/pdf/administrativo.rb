# PDF del reporte administrativo (Reportes::Administrativo). Productos: los que más y menos dejan; la lista completa
# va en el Excel.
module Reportes
  module Pdf
    class Administrativo < Documento
      PRODUCTOS = 15

      def initialize(reporte, **encabezado)
        super(**encabezado)
        @reporte = reporte
      end

      private
        def pct(decimas) = Formato.porcentaje(decimas)

        def cuerpo(pdf)
          r = @reporte
          res = r.resumen
          seccion pdf, "Resumen (sin ISV)"
          tabla pdf, [ "Concepto", "Monto" ], [
            [ "Ventas (notas de crédito restadas)", dinero(res.venta) ],
            [ "Costo de lo vendido", dinero(-res.costo) ],
            [ "Utilidad bruta · margen #{pct(res.margen_decimas)}", dinero(res.utilidad) ],
            [ "Gastos de caja chica", dinero(-r.gastos_caja_chica) ],
            [ "Utilidad después de gastos", dinero(r.utilidad_despues_de_gastos) ]
          ], derecha: [ 1 ], negrita_ultima: true

          if r.por_dia.size > 1
            seccion pdf, "Por día"
            tabla pdf, [ "Fecha", "Ventas", "Costo", "Utilidad", "Margen" ],
                  r.por_dia.map { |f| [ Formato.fecha(f.clave), dinero(f.venta), dinero(f.costo), dinero(f.utilidad), pct(f.margen_decimas) ] },
                  derecha: [ 1, 2, 3, 4 ]
          end

          seccion pdf, "Por categoría"
          tabla pdf, [ "Categoría", "Ventas", "Utilidad", "Margen" ],
                r.por_categoria.map { |f| [ f.nombre, dinero(f.venta), dinero(f.utilidad), pct(f.margen_decimas) ] }, derecha: [ 1, 2, 3 ]

          productos(pdf, "Los que más dejan", r.por_producto.first(PRODUCTOS))
          productos(pdf, "Los que menos dejan", r.por_producto.last(PRODUCTOS).reverse) if r.por_producto.size > PRODUCTOS

          seccion pdf, "Por vendedor"
          tabla pdf, [ "Vendedor", "Documentos", "Ventas", "Descuentos", "Utilidad", "Margen" ],
                r.por_vendedor.map { |f|
                  [ f.nombre, f.documentos, dinero(f.venta), dinero(f.descuento), dinero(f.utilidad), pct(f.margen_decimas) ]
                }, derecha: [ 1, 2, 3, 4, 5 ]

          d = r.descuentos
          seccion pdf, "Descuentos"
          tabla pdf, [ "Concepto", "Valor" ], [
            [ "Descuentos dados (sin ISV)", dinero(d.total) ],
            [ "Documentos con descuento", d.documentos_con_descuento ],
            [ "Pasaron del límite con autorización", d.autorizados ],
            [ "Sobre la ganancia antes de descuentos", pct(d.sobre_ganancia_decimas) ],
            *d.por_autorizador.map { |a| [ "Autorizó #{a[:nombre]} (#{a[:documentos]})", dinero(a[:descuento]) ] }
          ], derecha: [ 1 ]

          return if r.bajo_costo.empty?

          seccion pdf, "Vendidos bajo costo"
          tabla pdf, [ "Fecha", "Documento", "Producto", "Vendedor", "Pérdida" ],
                r.bajo_costo.first(Reportes::Administrativo::TOPE_BAJO_COSTO).map { |x|
                  [ Formato.fecha(x.fecha), "#{x.documento_tipo} #{x.documento}", x.descripcion, r.nombre_usuario(x.usuario_id),
                    dinero(x.perdida) ]
                }, derecha: [ 4 ]
        end

        def productos(pdf, titulo, filas)
          seccion pdf, titulo
          tabla pdf, [ "Producto", "Unidades", "Ventas", "Utilidad", "Margen" ],
                filas.map { |f| [ f.nombre, Formato.cantidad(f.unidades_milesimas), dinero(f.venta), dinero(f.utilidad), pct(f.margen_decimas) ] },
                derecha: [ 1, 2, 3, 4 ]
        end
    end
  end
end
