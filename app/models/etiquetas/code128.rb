# Code 128 propio (docs/DECISIONES.md, "Etiquetas y escaneo"): para clientes con pistolas 1D viejas que no leen QR.
#
#   Etiquetas::Code128.new("LL2055516MI").svg  # => "<svg …><rect …/>…</svg>"
#
# Subconjunto B (ASCII 32–126). Si el código es solo dígitos, de largo par y de 4 o más, usa el subconjunto C
# (dos dígitos por símbolo), que sale más angosto. Dígito verificador módulo 103, símbolo de parada y zona libre de
# 10 módulos a cada lado. Sin ñ ni tildes: Code 128 no las trae sin FNC4, y las pistolas tampoco las teclean bien.
module Etiquetas
  class Code128
    class CaracterNoValido < ArgumentError; end

    # Anchos de barra y espacio de cada valor (0–102), los tres arranques (103 A, 104 B, 105 C) y la parada (106).
    PATRONES = %w[
      212222 222122 222221 121223 121322 131222 122213 122312 132212 221213
      221312 231212 112232 122132 122231 113222 123122 123221 223211 221132
      221231 213212 223112 312131 311222 321122 321221 312212 322112 322211
      212123 212321 232121 111323 131123 131321 112313 132113 132311 211313
      231113 231311 112133 112331 132131 113123 113321 133121 313121 211331
      231131 213113 213311 213131 311123 311321 331121 312113 312311 332111
      314111 221411 431111 111224 111422 121124 121421 141122 141221 112214
      112412 122114 122411 142112 142211 241211 221114 413111 241112 134111
      111242 121142 121241 114212 124112 124211 411212 421112 421211 212141
      214121 412121 111143 111341 131141 114113 114311 411113 411311 113141
      114131 311141 411131 211412 211214 211232 2331112
    ].freeze

    INICIO_B = 104
    INICIO_C = 105
    PARADA = 106
    ZONA_LIBRE = 10 # módulos

    attr_reader :codigo

    def initialize(codigo)
      @codigo = codigo.to_s
      raise CaracterNoValido, "El código está vacío." if @codigo.empty?

      malos = @codigo.each_char.reject { |c| c.ord.between?(32, 126) }.uniq
      return if malos.empty?

      raise CaracterNoValido, "Code 128 no puede llevar #{malos.map { |c| "«#{c}»" }.join(", ")}: " \
                              "use solo letras sin tilde, números y signos simples."
    end

    # Valores de los símbolos: arranque, datos, verificador y parada.
    def valores
      datos = if subconjunto_c?
        [ INICIO_C ] + codigo.scan(/\d\d/).map(&:to_i)
      else
        [ INICIO_B ] + codigo.each_char.map { |c| c.ord - 32 }
      end
      verificador = datos.each_with_index.sum { |valor, i| i.zero? ? valor : valor * i } % 103
      datos + [ verificador, PARADA ]
    end

    def subconjunto_c? = codigo.match?(/\A(\d\d){2,}\z/)

    # Anchos alternados barra, espacio, barra… de todo el símbolo, sin la zona libre.
    def anchos = valores.flat_map { |valor| PATRONES.fetch(valor).chars.map(&:to_i) }

    def modulos = anchos.sum + (2 * ZONA_LIBRE)

    # SVG escalable: un módulo = 1 unidad del viewBox; la altura la pone el CSS de la etiqueta.
    def svg(alto: 50)
      x = ZONA_LIBRE
      barras = anchos.each_with_index.filter_map do |ancho, i|
        rect = (%(<rect x="#{x}" y="0" width="#{ancho}" height="#{alto}"/>) if i.even?)
        x += ancho
        rect
      end
      %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 #{modulos} #{alto}" preserveAspectRatio="none" ) +
        %(shape-rendering="crispEdges" role="img" aria-label="Código de barras #{ERB::Util.html_escape(codigo)}">) +
        %(<rect width="#{modulos}" height="#{alto}" fill="#fff"/><g fill="#000">#{barras.join}</g></svg>)
    end
  end
end
