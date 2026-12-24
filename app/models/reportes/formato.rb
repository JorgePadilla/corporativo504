# Formatos de los reportes y sus exportaciones. Montos en centavos INTEGER; nada pasa por float.
#
#   Reportes::Formato.decimal(123456)   # => "1234.56"  (archivos para el SAR y Excel)
#   Reportes::Formato.decimal(-1200)    # => "-12.00"
#   Reportes::Formato.fecha(Date.new(2026, 12, 5))  # => "05/12/2026"
#   Reportes::Formato.campo("Pulpería | Centro\n")  # => "Pulpería / Centro" (archivos delimitados con |)
#   Reportes::Formato.porcentaje(375)   # => "37.5 %" (décimas de punto)
module Reportes
  module Formato
    # Filas del desglose por tarifa (Art. 10 y 38): [etiqueta, miembro de Reportes::Totales].
    TARIFAS = [
      [ "Exento", :exento ],
      [ "Exonerado", :exonerado ],
      [ "Gravado 15 %", :gravado15 ],
      [ "ISV 15 %", :isv15 ],
      [ "Gravado 18 %", :gravado18 ],
      [ "ISV 18 %", :isv18 ],
      [ "Descuentos y rebajas", :descuentos ],
      [ "Total", :total ]
    ].freeze

    FORMAS_DE_PAGO = { "efectivo" => "Efectivo", "tarjeta" => "Tarjeta", "transferencia" => "Transferencia",
                       "credito" => "Crédito" }.freeze

    module_function

    def decimal(centavos)
      raise TypeError, "centavos debe ser Integer (recibió #{centavos.class})" unless centavos.is_a?(Integer)

      format("%s%d.%02d", centavos.negative? ? "-" : "", centavos.abs / 100, centavos.abs % 100)
    end

    def fecha(dia) = dia&.strftime("%d/%m/%Y")
    def fecha_hora(instante) = instante&.in_time_zone(Periodo::ZONA)&.strftime("%d/%m/%Y %H:%M")
    def hora(instante) = instante && I18n.l(instante.in_time_zone(Periodo::ZONA), format: "%l:%M %P").strip

    # Texto para un archivo delimitado con "|": sin el separador ni saltos de línea.
    def campo(texto) = texto.to_s.tr("|", "/").gsub(/[\r\n\t]+/, " ").strip

    def forma_de_pago(forma) = FORMAS_DE_PAGO.fetch(forma.to_s, forma.to_s.humanize)

    # Porcentaje dado en décimas de punto (375 => "37.5 %", -42 => "-4.2 %"); nil => "—".
    def porcentaje(decimas)
      return "—" if decimas.nil?

      format("%s%d.%d %%", decimas.negative? ? "-" : "", decimas.abs / 10, decimas.abs % 10)
    end

    # Cantidad en milésimas como texto (2500 => "2.5", 3000 => "3").
    def cantidad(milesimas)
      entero, resto = milesimas.abs.divmod(Cantidad::ESCALA)
      texto = resto.zero? ? entero.to_s : format("%d.%03d", entero, resto).sub(/0+\z/, "")
      milesimas.negative? ? "-#{texto}" : texto
    end
  end
end
