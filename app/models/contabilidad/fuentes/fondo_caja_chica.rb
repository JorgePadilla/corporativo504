# Caja chica creada después de la fecha de inicio: su fondo entra a "caja chica" contra "efectivo por clasificar" (de
# dónde salió el dinero lo reclasifica el contador). Con la contabilidad activa el fondo ya no se edita: se cambia con un
# ajuste o una reposición (CajaChica).
module Contabilidad
  module Fuentes
    class FondoCajaChica < Base
      def evento = "fondo"
      def alcance = ::CajaChica.includes(:tienda)

      def asiento(caja)
        { fecha: fecha_de(caja.created_at), tienda: caja.tienda, concepto: "Fondo de la caja chica de #{caja.tienda.nombre}",
          lineas: [ { cuenta: :caja_chica, debe: caja.fondo_centavos }, { cuenta: :efectivo_por_clasificar, haber: caja.fondo_centavos } ] }
      end
    end
  end
end
