# Tamaños del rollo de etiquetas. La empresa guarda el de siempre (empresas.tamano_etiqueta) y cada impresión puede
# escoger otro (?tamano=): la llantera tiene dos impresoras a la vez, la chica para las usadas y la de 4×6 pulgadas
# para las premium. 100x150 es la de 4×6 (101.6 × 152.4 mm, vertical). Mismos nombres que el enum de Empresa.
#
#   Etiquetas::Tamano.escoger("100x150", empresa)  # => "100x150"
#   Etiquetas::Tamano.escoger("A4", empresa)       # => empresa.tamano_etiqueta
#   Etiquetas::Tamano.pagina("100x150")            # => "101.6mm 152.4mm"
module Etiquetas
  module Tamano
    # nombre => [ancho, alto] en milímetros
    MEDIDAS = { "50x25" => [ 50, 25 ], "100x50" => [ 100, 50 ], "100x150" => [ 101.6, 152.4 ] }.freeze
    NOMBRES = {
      "50x25" => "50 × 25 mm (2 × 1 pulgadas)",
      "100x50" => "100 × 50 mm (4 × 2 pulgadas)",
      "100x150" => "4 × 6 pulgadas (101.6 × 152.4 mm)"
    }.freeze

    module_function

    def todos = MEDIDAS.keys

    # El tamaño pedido si es uno de la lista; si no, el de la empresa.
    def escoger(texto, empresa)
      texto.is_a?(String) && MEDIDAS.key?(texto) ? texto : empresa.tamano_etiqueta
    end

    def pagina(tamano) = MEDIDAS.fetch(tamano).map { |mm| "#{mm}mm" }.join(" ")

    def nombre(tamano) = NOMBRES.fetch(tamano)

    def opciones = NOMBRES.map { |tamano, nombre| [ nombre, tamano ] }
  end
end
