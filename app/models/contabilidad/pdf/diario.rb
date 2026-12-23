# PDF del Libro Diario (Contabilidad::LibroDiario): una tabla por partida.
module Contabilidad
  module Pdf
    class Diario < Reportes::Pdf::Documento
      def initialize(diario, **encabezado)
        super(**encabezado)
        @diario = diario
      end

      private
        def cuerpo(pdf)
          if @diario.partidas.empty?
            parrafo pdf, "Sin partidas contabilizadas en el rango.", size: 9, color: TENUE
            return
          end

          @diario.partidas.each do |p|
            seccion pdf, "#{p.numero_visible} · #{Reportes::Formato.fecha(p.fecha)} · #{p.concepto}"
            filas = p.lineas.map do |l|
              [ l.cuenta_contable.etiqueta, l.descripcion.to_s, (dinero(l.debe_centavos) if l.debe_centavos.positive?).to_s,
                (dinero(l.haber_centavos) if l.haber_centavos.positive?).to_s ]
            end
            filas << [ "Total", "", dinero(p.total_debe), dinero(p.total_haber) ]
            tabla pdf, [ "Cuenta", "Descripción", "Debe", "Haber" ], filas, derecha: [ 2, 3 ], negrita_ultima: true
          end
          seccion pdf, "Total del rango: debe #{dinero(@diario.total_debe)} · haber #{dinero(@diario.total_haber)}"
        end
    end
  end
end
