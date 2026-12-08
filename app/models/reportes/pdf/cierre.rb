# PDF del cierre diario, semanal o mensual (Reportes::Cierre).
module Reportes
  module Pdf
    class Cierre < Documento
      TIENDAS_POR_TABLA = 5
      def initialize(cierre, **encabezado)
        super(**encabezado)
        @cierre = cierre
      end

      private
        def cuerpo(pdf)
          c = @cierre
          seccion pdf, "Resumen"
          tabla pdf, [ "Concepto", "Documentos", "Total" ], [
            [ "Facturas emitidas", c.ventas.documentos, dinero(c.ventas.total) ],
            [ "Notas de crédito (se restan)", c.notas_credito.documentos, dinero(-c.notas_credito.total) ],
            [ "Neto del periodo", "", dinero(c.neto.total) ],
            [ "Facturas anuladas (no suman)", c.anuladas.documentos, dinero(c.anuladas.total) ]
          ], derecha: [ 1, 2 ]

          seccion pdf, "Desglose por tarifa"
          tabla pdf, [ "Tarifa", "Facturas", "Notas de crédito", "Neto" ],
                Formato::TARIFAS.map { |etiqueta, campo|
                  [ etiqueta, dinero(c.ventas.public_send(campo)), dinero(-c.notas_credito.public_send(campo)),
                    dinero(c.neto.public_send(campo)) ]
                }, derecha: [ 1, 2, 3 ], negrita_ultima: true

          seccion pdf, "Formas de pago"
          tabla pdf, [ "Forma", "Cobrado", "Devuelto", "Neto" ],
                c.formas_de_pago.map { |f|
                  [ Formato.forma_de_pago(f[:forma]), dinero(f[:cobrado]), dinero(-f[:devuelto]), dinero(f[:neto]) ]
                }, derecha: [ 1, 2, 3 ]

          if c.dias.size > 1
            seccion pdf, "Por día"
            tabla pdf, [ "Fecha", "Facturas", "Total facturas", "Notas de crédito", "Neto" ],
                  c.dias.map { |d|
                    [ Formato.fecha(d.fecha), d.ventas.documentos, dinero(d.ventas.total), dinero(-d.notas_credito.total),
                      dinero(d.neto.total) ]
                  }, derecha: [ 1, 2, 3, 4 ]
          end

          ventas_por_tienda(pdf, c.ventas_por_tienda) if c.varias_tiendas?

          seccion pdf, "Turnos de caja"
          tabla pdf, [ "Tienda", "Caja", "Cajero", "Apertura", "Cierre", "Movimientos", "Esperado", "Contado", "Diferencia" ],
                c.turnos.map { |t|
                  [ t.tienda.nombre, t.caja.nombre, t.usuario.nombre, Formato.fecha_hora(t.abierta_at),
                    t.cerrada_at ? Formato.fecha_hora(t.cerrada_at) : "Abierta",
                    dinero(t.neto_movimientos),
                    dinero(t.efectivo_esperado_guardado_centavos || t.efectivo_esperado_calculado_centavos),
                    dinero(t.efectivo_contado_centavos), dinero(t.diferencia_centavos) ]
                }, derecha: [ 5, 6, 7, 8 ]
        end

        # Neto por tienda y día. Con muchas tiendas la tabla se parte en grupos (para que quepa en la hoja carta);
        # la columna Total (todas las tiendas) va en el último grupo. La última fila es el total del periodo.
        def ventas_por_tienda(pdf, vt)
          seccion pdf, "Ventas por tienda (neto)"
          grupos = vt.tiendas.each_slice(TIENDAS_POR_TABLA).to_a
          grupos.each_with_index do |tiendas, i|
            con_total = i == grupos.size - 1
            filas = vt.fechas.map do |fecha|
              [ Formato.fecha(fecha), *tiendas.map { |t| dinero(vt.neto(t, fecha)) }, *(dinero(vt.total_dia(fecha)) if con_total) ]
            end
            filas << [ "Total consolidado", *tiendas.map { |t| dinero(vt.total_tienda(t)) }, *(dinero(vt.total) if con_total) ]
            pdf.move_down 6 unless i.zero?
            tabla pdf, [ "Fecha", *tiendas.map(&:nombre), *("Total" if con_total) ], filas,
                  derecha: (1..(tiendas.size + (con_total ? 1 : 0))).to_a, negrita_ultima: true
          end
        end
    end
  end
end
