# PDF del Libro de Inventarios y Balances (Contabilidad::LibroInventarios): inventario por tienda, balance y resultados.
module Contabilidad
  module Pdf
    class LibroInventarios < Reportes::Pdf::Documento
      include Estados

      def initialize(libro, **encabezado)
        super(**encabezado)
        @libro = libro
      end

      private
        def cuerpo(pdf)
          libro = @libro
          parrafo pdf, "Código de Comercio Art. 430. Inventario valorizado a costo promedio en la fecha de corte.", size: 9, color: TENUE
          seccion(pdf, "1. Inventario valorizado")
          libro.inventarios.each do |inv|
            parrafo pdf, "#{inv.tienda.nombre} · #{inv.tienda.establecimiento}", size: 10, style: :bold
            filas = inv.lineas.map do |l|
              [ l.producto.codigo, l.producto.nombre, Cantidad.formatear(l.cantidad_milesimas, unidad: l.producto.unidad),
                dinero(l.costo_unitario), dinero(l.valor) ]
            end
            filas << [ "", "Redondeo", "", "", dinero(inv.redondeo) ] if inv.redondeo.nonzero?
            filas << [ "", "Total", "", "", dinero(inv.total) ]
            tabla pdf, [ "Código", "Producto", "Cantidad", "Costo unitario", "Valor" ], filas, derecha: [ 2, 3, 4 ], negrita_ultima: true
            parrafo pdf, "Saldo de Inventario en libros: #{dinero(inv.saldo_libros)}#{" (diferencia #{dinero(inv.diferencia)}, la ajusta el cierre del mes)" unless inv.cuadra?}",
                    size: 8, color: TENUE
            pdf.move_down 6
          end
          parrafo pdf, "Inventario de la empresa: #{dinero(libro.total_inventario)}", size: 10, style: :bold

          pdf.start_new_page
          bg = libro.balance
          seccion(pdf, "2. Balance General al #{Reportes::Formato.fecha(bg.fecha)}")
          parrafo pdf, (bg.cuadra? ? "Cuadra: Activo = Pasivo + Patrimonio." : "NO cuadra: diferencia #{dinero(bg.diferencia)}."), size: 9, color: TENUE
          estado(pdf, bg.secciones, [ "Saldo" ], resumen: resumen_balance(bg))

          pdf.start_new_page
          er = libro.resultados
          seccion(pdf, "3. Estado de Resultados del #{Reportes::Formato.fecha(libro.inicio_ejercicio)} al #{Reportes::Formato.fecha(bg.fecha)}")
          estado(pdf, er.secciones_del_periodo, [ "Ejercicio" ],
                 resumen: [ [ "Utilidad bruta (ingresos − costos)", [ er.utilidad_bruta.first ] ], [ "Utilidad (pérdida) neta", [ er.utilidad_neta.first ] ] ])
        end
    end
  end
end
