# Escoge el símbolo de la etiqueta según la configuración de la empresa (empresas.formato_etiqueta).
#
#   Etiquetas::Simbolo.svg(Current.empresa, producto.codigo)  # => SVG seguro para la vista
#   Etiquetas::Simbolo.seguro_para_pistola?("205/55R16")       # => false
module Etiquetas
  module Simbolo
    # Letras sin tilde y números. La pistola USB teclea como un teclado de EE. UU.: con la PC en teclado
    # latinoamericano, signos como / - ' salen cambiados y el código no se encuentra.
    SEGURO = /\A[A-Za-z0-9]+\z/

    module_function

    def generador(empresa, codigo) = empresa.etiqueta_code128? ? Code128.new(codigo) : Qr.new(codigo)

    def svg(empresa, codigo) = generador(empresa, codigo).svg.html_safe # rubocop:disable Rails/OutputSafety -- SVG propio, el código va escapado

    def seguro_para_pistola?(codigo) = codigo.to_s.match?(SEGURO)
  end
end
