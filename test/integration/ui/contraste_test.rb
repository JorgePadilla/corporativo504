require "test_helper"

# Frente ui: el texto pequeño (text-xs / text-sm) cumple WCAG AA (4.5:1). Los tonos de texto del tema (primario,
# acento, éxito, aviso, error) pasan AA sobre la tarjeta blanca y sobre el fondo (hallazgo de QA: el cian #0891B2, el
# verde #059669 y el rojo #DC2626 no llegaban; ahora son #0E7490, #047857 y #B91C1C).
class ContrasteUiTest < ActionDispatch::IntegrationTest
  AA = 4.5
  TAMANOS_PEQUENOS = %w[text-xs text-sm].freeze
  # Tonos de Tailwind v4 que usan los componentes para texto pequeño (oklch del tema, pasado a hex).
  TAILWIND = { "cyan-800" => "#005F78", "emerald-700" => "#007A55", "red-700" => "#C10007" }.freeze

  test "los rótulos pequeños del login y de escoger empresa no usan el cian de acento y cumplen AA" do
    get new_session_path
    assert_texto_pequeno_legible "login"
    assert_select "p.text-xs.text-primario", /Acceso seguro/

    post session_path, params: { email: usuarios(:admin).email, password: "otra" }
    follow_redirect!
    assert_select "#alert.text-sm"
    assert_texto_pequeno_legible "login con aviso"

    iniciar_sesion(usuarios(:dueno), empresa: empresas(:secundaria))
    get seleccion_empresa_path
    assert_texto_pequeno_legible "escoger empresa"
    assert_select "p.text-xs.text-primario", /Hola/
  end

  test "los tonos de texto del tema cumplen AA sobre la tarjeta y sobre el fondo" do
    %w[texto tenue primario acento exito aviso error].product(%w[superficie fondo]).each do |texto, base|
      assert_operator contraste(color(texto), color(base)), :>=, AA,
                      "text-#{texto} sobre #{base} da #{contraste(color(texto), color(base)).round(2)}:1"
    end
  end

  test "cada tono de Badge y Flash cumple AA entre su texto y su fondo" do
    BadgeComponent::TONOS.merge(FlashComponent::TONOS).each do |tono, clases|
      texto = clases[/(?<![\w:-])text-([\w-]+)/, 1]
      fondo = clases[/(?<![\w:-])bg-([\w-]+)/, 1]

      assert_operator contraste(color(texto), color(fondo)), :>=, AA,
                      "#{tono}: text-#{texto} sobre bg-#{fondo} da #{contraste(color(texto), color(fondo)).round(2)}:1"
    end
  end

  private
    # Cada elemento con tamaño pequeño y color de texto propio, contra la tarjeta (blanca) y el fondo de la página.
    def assert_texto_pequeno_legible(pantalla)
      revisados = 0
      Nokogiri::HTML5(response.body).css("[class]").each do |elemento|
        clases = elemento["class"].split
        next unless clases.intersect?(TAMANOS_PEQUENOS)

        token = clases.filter_map { |clase| clase[/\Atext-(.+)\z/, 1] }.find { |nombre| color(nombre, opcional: true) }
        next unless token

        revisados += 1
        %w[superficie fondo].each do |base|
          valor = contraste(color(token), color(base))
          assert_operator valor, :>=, AA,
                          "#{pantalla}: text-#{token} en #{elemento.text.strip.inspect} da #{valor.round(2)}:1 sobre #{base}"
        end
      end
      assert_operator revisados, :>, 0, "#{pantalla}: no se revisó ningún texto pequeño"
    end

    def color(nombre, opcional: false)
      @tokens ||= Rails.root.join("app/assets/tailwind/application.css").read
                       .scan(/--color-([\w-]+):\s*(#\h{6})/).to_h.merge(TAILWIND)
      @tokens.fetch(nombre) { opcional ? nil : flunk("color desconocido: #{nombre}") }
    end

    def luminancia(hex)
      hex.delete("#").scan(/../).map { |c| c.to_i(16) / 255.0 }
         .map { |c| c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 }
         .zip([ 0.2126, 0.7152, 0.0722 ]).sum { |c, peso| c * peso }
    end

    def contraste(a, b)
      clara, oscura = [ luminancia(a), luminancia(b) ].sort.reverse
      (clara + 0.05) / (oscura + 0.05)
    end
end
