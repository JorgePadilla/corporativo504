# QR de la etiqueta con la gem rqrcode (aprobada por Jorge el 2026-12-06). Guarda solo el código del producto:
# la pistola 2D lo teclea y manda Enter.
#
#   Etiquetas::Qr.new("LL2055516MI").svg  # => "<svg …><path …/></svg>"
module Etiquetas
  class Qr
    ZONA_LIBRE = 4 # módulos, la mínima de la norma

    attr_reader :codigo

    def initialize(codigo)
      @codigo = codigo.to_s
      raise ArgumentError, "El código está vacío." if @codigo.empty?
    end

    # Nivel M: aguanta ~15 % de la etiqueta rayada o sucia sin crecer mucho.
    def svg
      salida = RQRCode::QRCode.new(codigo, level: :m).as_svg(
        module_size: 1, offset: ZONA_LIBRE, use_path: true, viewbox: true, shape_rendering: "crispEdges",
        svg_attributes: { role: "img", "aria-label": "Código QR #{ERB::Util.html_escape(codigo)}" }
      )
      salida.sub(/\A<\?xml[^>]*\?>\s*/, "") # va dentro del HTML: sin la declaración XML
    end
  end
end
