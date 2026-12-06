# Sumas de documentos por tarifa, en centavos (INTEGER, nunca float). `documentos` = cuántos documentos.
# Se arman desde las vistas (VentaDiaria.totales, NotaCreditoDiaria.totales) o desde una consulta de
# facturas (Totales.de_facturas). Las notas de crédito se guardan positivas: el reporte las resta con `-`.
#
#   neto = ventas - notas_credito   # Totales con cada tarifa restada
module Reportes
  Totales = Data.define(:documentos, :exento, :exonerado, :gravado15, :gravado18, :isv15, :isv18, :descuentos, :total) do
    def self.cero = new(*Array.new(members.size, 0))

    # Columnas de las vistas v_ventas_diarias / v_notas_credito_diarias (conteo: num_facturas o num_notas).
    def self.sumas_de_vista(conteo)
      [ conteo, :exento, :exonerado, :gravado15, :gravado18, :isv15, :isv18, :descuentos, :total ]
        .map { |columna| Arel.sql("COALESCE(SUM(#{columna}), 0)") }
    end

    # Mismas sumas sobre la tabla facturas (en el orden de los miembros).
    def self.sumas_de_facturas
      [ "COUNT(facturas.id)",
        *%w[subtotal_exento subtotal_exonerado subtotal_g15 subtotal_g18 isv15 isv18 descuento total]
          .map { |columna| "COALESCE(SUM(facturas.#{columna}_centavos), 0)" } ].map { |sql| Arel.sql(sql) }
    end

    # Sumas de una consulta de Factura (con el tenant fijado).
    def self.de_facturas(relacion) = new(*relacion.pick(*sumas_de_facturas))

    def +(otro) = self.class.new(*members.map { |m| public_send(m) + otro.public_send(m) })
    def -(otro) = self.class.new(*members.map { |m| public_send(m) - otro.public_send(m) })

    def isv = isv15 + isv18
    def vacio? = documentos.zero? && total.zero?
  end
end
