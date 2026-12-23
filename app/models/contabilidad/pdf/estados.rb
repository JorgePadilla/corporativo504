# Piezas comunes de los PDF de los estados financieros: una sección (Arbol::Fila con montos por columna) como tabla.
module Contabilidad
  module Pdf
    module Estados
      private
        # columnas: títulos de las columnas de montos. resumen: [[texto, montos]] filas finales.
        def estado(pdf, secciones, columnas, resumen: [])
          secciones.each do |parte|
            filas = parte.filas.map do |f|
              [ f.cuenta.codigo, "#{"  " * (f.nivel - 1)}#{f.cuenta.nombre}", *f.montos.map { |m| dinero(m) } ]
            end
            filas << [ "", "Total #{parte.titulo.downcase}", *Array(parte.totales).map { |m| dinero(m) } ]
            seccion(pdf, parte.titulo)
            tabla pdf, [ "Código", "Cuenta", *columnas ], filas, derecha: (2...(2 + columnas.size)).to_a, negrita_ultima: true
          end
          return if resumen.empty?

          pdf.move_down 8
          filas = resumen.map { |texto, montos| [ "", texto, *Array(montos).map { |m| dinero(m) } ] }
          tabla pdf, [ "", "Resumen", *columnas ], filas, derecha: (2...(2 + columnas.size)).to_a
        end

        def resumen_balance(bg)
          [ [ "Resultado del ejercicio en curso (aún no cerrado)", [ bg.resultado_en_curso ] ], [ "Total activo", [ bg.total_activo ] ],
            [ "Total pasivo + patrimonio + resultado", [ bg.total_pasivo_y_patrimonio ] ] ]
        end
    end
  end
end
