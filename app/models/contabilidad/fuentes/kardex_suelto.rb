# Movimientos del kardex que no son de un documento con su propia fuente (factura, nota, recibo, compra, orden de
# consumo, conteo):
#
#   traslado   las dos mitades (misma referencia TR-…): inventario de la tienda destino contra la de origen. Entre bodegas
#              de la misma tienda no mueve la contabilidad (queda ligado sin partida).
#   carga      entrada sin compra (carga inicial o importación de existencias) contra "ajustes de apertura", agrupada por
#              referencia, tienda y día.
#   ajuste     ajuste manual: + contra sobrantes de inventario; − pérdida de inventario. Uno por movimiento.
#   kardex     cualquier otro movimiento suelto (sin documento conocido): contra el costo de venta. Uno por movimiento.
#
# La partida lleva como origen el primer movimiento del grupo (MovimientoInventario) y el evento del grupo.
module Contabilidad
  module Fuentes
    class KardexSuelto < Base
      Grupo = Data.define(:ancla, :evento, :movimientos)

      def self.nombre = "Movimientos sueltos del kardex"
      def evento = "kardex"
      def origen_type = "MovimientoInventario"
      def alcance = ::MovimientoInventario.all

      # Movimientos sin contabilizar que ninguna otra fuente reclama.
      def pendientes(hasta: nil)
        relacion = kardex_sin_contabilizar.where(compra_id: nil, orden_consumo_id: nil)
                                          .where.not("movimientos_inventario.tipo = 'ajuste' AND movimientos_inventario.referencia GLOB 'CONTEO-*'")
                                          .where.not(referencia: ::Factura.select(:numero))
                                          .where.not(referencia: ::Recibo.select(:referencia))
        # where.not(referencia: …) deja fuera los NULL: se suman aparte.
        relacion = relacion.or(kardex_sin_contabilizar.where(referencia: nil, compra_id: nil, orden_consumo_id: nil))
        relacion = relacion.where(created_at: ...fin_del_dia(hasta)) if hasta
        relacion.order(:id)
      end

      def cada_pendiente(lote: nil)
        grupos(pendientes.to_a).each { |grupo| yield grupo }
      end

      def clave(grupo) = [ origen_type, grupo.ancla.id, grupo.evento ]

      def contabilizar!(grupo)
        Partida.transaction(requires_new: true) do
          lineas = lineas(grupo).reject { |l| l[:debe].to_i - l[:haber].to_i == 0 }
          next ligar_kardex!(nil, grupo.movimientos) if lineas.empty?

          ancla = grupo.ancla
          partida = Asiento.contabilizar!(fecha: fecha_de(ancla.created_at), tienda: ::Tienda.find(tienda_de_bodega(ancla.bodega_id)),
                                          concepto: concepto(grupo), lineas: lineas, tipo: "automatica",
                                          origen: ancla, evento: grupo.evento)
          ligar_kardex!(partida, grupo.movimientos)
          partida
        end
      end

      private
        def grupos(movimientos)
          traslados, otros = movimientos.partition { |m| m.tipo.start_with?("traslado") }
          cargas, sueltos = otros.partition(&:tipo_compra?)

          traslados.group_by { |m| m.referencia.to_s.presence || "mov-#{m.id}" }.values.map { |ms| grupo("traslado", ms) } +
            cargas.group_by { |m| [ m.referencia, tienda_de_bodega(m.bodega_id), fecha_de(m.created_at) ] }.values.map { |ms| grupo("carga", ms) } +
            sueltos.map { |m| grupo(m.tipo_ajuste? ? "ajuste" : "kardex", [ m ]) }
        end

        def grupo(evento, movimientos) = Grupo.new(ancla: movimientos.min_by(&:id), evento: evento, movimientos: movimientos)

        def lineas(grupo)
          case grupo.evento
          when "traslado" then lineas_de_inventario(grupo.movimientos, contra: :ajuste_valuacion)
          when "carga" then lineas_de_inventario(grupo.movimientos, contra: :apertura)
          when "ajuste"
            sobrantes, faltantes = grupo.movimientos.partition { |m| m.cantidad_milesimas.positive? }
            lineas_de_inventario(sobrantes, contra: :sobrantes_inventario) + lineas_de_inventario(faltantes, contra: :perdidas_inventario)
          else lineas_de_inventario(grupo.movimientos, contra: :costo_ventas)
          end
        end

        def concepto(grupo)
          ancla = grupo.ancla
          texto = case grupo.evento
          when "traslado" then "Traslado #{ancla.referencia}"
          when "carga" then "Carga de inventario #{ancla.referencia}".strip
          when "ajuste" then "Ajuste de inventario: #{ancla.nota}"
          else "Movimiento de inventario (#{ancla.tipo}) #{ancla.referencia}".strip
          end
          texto.truncate(400)
        end
    end
  end
end
