# Movimiento de caja chica:
#   gasto       la cuenta de su categoría (CategoriaGasto) contra caja chica
#   reposicion  caja chica contra la caja de ventas (con la sesión del turno, si salió de la caja) o contra "efectivo por
#               clasificar" (reposición externa)
#   ajuste      + caja chica contra otros ingresos; − otros gastos contra caja chica
module Contabilidad
  module Fuentes
    class MovimientoDeCajaChica < Base
      def evento = "registro"
      # El gasto que deja un pago a proveedor por caja chica lo contabiliza el pago (PagoProveedor).
      def alcance = ::MovimientoCajaChica.where.not(id: ::PagoProveedor.where.not(movimiento_caja_chica_id: nil).select(:movimiento_caja_chica_id))
                                         .includes(caja_chica: :tienda, movimiento_caja: :sesion_caja)

      def asiento(movimiento)
        tienda = movimiento.caja_chica.tienda
        sesion = movimiento.movimiento_caja&.sesion_caja
        { fecha: fecha_de(movimiento.created_at), tienda: tienda, sesion_caja: sesion,
          concepto: "Caja chica de #{tienda.nombre}: #{movimiento.descripcion}".truncate(400), lineas: lineas(movimiento, sesion) }
      end

      private
        def lineas(movimiento, sesion)
          monto = movimiento.monto_centavos
          case movimiento.tipo
          when "gasto"
            [ { cuenta: cuenta_de_categoria(movimiento.categoria), debe: monto }, { cuenta: :caja_chica, haber: monto } ]
          when "reposicion"
            [ { cuenta: :caja_chica, debe: monto }, { cuenta: sesion ? :caja : :efectivo_por_clasificar, haber: monto } ]
          else
            contra = monto.positive? ? :otros_ingresos : :otros_gastos
            [ { cuenta: :caja_chica, debe: monto }, { cuenta: contra, haber: monto } ]
          end
        end

        def cuenta_de_categoria(codigo)
          ::CategoriaGasto.find_by(codigo: codigo)&.cuenta_contable || :otros_gastos
        end
    end
  end
end
