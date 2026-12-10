require "test_helper"

# Textos de los avisos de vencimiento: prueba contra suscripción pagada, fecha en español, mensualidad en dólares y a
# dónde escribir para renovar. Sin amenazas de bloqueo (todavía no existe).
class SuscripcionesMailerTest < ActionMailer::TestCase
  HOY = Date.new(2026, 12, 10)

  setup do
    @admin = usuarios(:admin)
    @pagada = Suscripcion.create!(empresa: empresas(:principal), pagado_hasta: HOY + 7, monto_mensual_centavos: 2_500)
    @prueba = Suscripcion.create!(empresa: empresas(:secundaria), prueba_hasta: HOY + 3, monto_mensual_centavos: 0)
    @app = Rails.configuration.x.app_name
  end

  test "suscripción pagada por vencer: vence el, fecha en español, mensualidad en dólares y contacto" do
    correo = SuscripcionesMailer.por_vencer(@pagada, @admin, 7)

    assert_equal [ @admin.email ], correo.to
    assert_equal "Su suscripción a #{@app} vence en 7 días", correo.subject
    cuerpos(correo).each do |cuerpo|
      assert_includes cuerpo, "su suscripción a #{@app} vence el 17 de diciembre de 2026 (en 7 días)"
      assert_includes cuerpo, "Pulpería La Principal"
      assert_includes cuerpo, "US$ 25.00"
      assert_includes cuerpo, "Para renovar, contáctenos en #{SuscripcionesMailer::CONTACTO}"
      assert_no_match(/prueba/i, cuerpo)
    end
  end

  test "prueba por vencer: su periodo de prueba termina el, sin mensualidad si no la hay" do
    correo = SuscripcionesMailer.por_vencer(@prueba, @admin, 3)

    assert_equal "Su periodo de prueba de #{@app} termina en 3 días", correo.subject
    cuerpos(correo).each do |cuerpo|
      assert_includes cuerpo, "su periodo de prueba de #{@app} termina el 13 de diciembre de 2026 (en 3 días)"
      assert_no_match(/mensualidad|US\$/, cuerpo)
      assert_includes cuerpo, SuscripcionesMailer::CONTACTO
    end
  end

  test "mañana y hoy en el asunto" do
    assert_equal "Su suscripción a #{@app} vence mañana", SuscripcionesMailer.por_vencer(@pagada, @admin, 1).subject
    assert_equal "Su suscripción a #{@app} vence hoy", SuscripcionesMailer.por_vencer(@pagada, @admin, 0).subject
    assert_equal "Su periodo de prueba de #{@app} termina hoy", SuscripcionesMailer.por_vencer(@prueba, @admin, 0).subject
  end

  test "vencida: venció ayer (pagada) o terminó ayer (prueba)" do
    pagada = SuscripcionesMailer.vencida(@pagada, @admin)
    assert_equal "Su suscripción a #{@app} venció ayer", pagada.subject
    cuerpos(pagada).each { |cuerpo| assert_includes cuerpo, "su suscripción a #{@app} venció el 17 de diciembre de 2026" }

    prueba = SuscripcionesMailer.vencida(@prueba, @admin)
    assert_equal "Su periodo de prueba de #{@app} terminó ayer", prueba.subject
    cuerpos(prueba).each { |cuerpo| assert_includes cuerpo, "su periodo de prueba de #{@app} terminó el 13 de diciembre de 2026" }
  end

  test "no menciona bloqueo ni suspensión del servicio" do
    [ SuscripcionesMailer.por_vencer(@pagada, @admin, 0), SuscripcionesMailer.vencida(@pagada, @admin),
      SuscripcionesMailer.vencida(@prueba, @admin) ].each do |correo|
      ([ correo.subject ] + cuerpos(correo)).each { |texto| assert_no_match(/bloque|suspen|cort/i, texto) }
    end
  end

  test "pago anual: lo dice junto a la mensualidad" do
    @pagada.update!(ciclo_meses: 12)
    correo = SuscripcionesMailer.por_vencer(@pagada, @admin, 7)
    assert_includes correo.text_part.body.decoded, "La mensualidad es de US$ 25.00 (pago anual)."
  end

  private
    # El HTML como texto visible (sin etiquetas) y el texto plano, con los espacios normalizados.
    def cuerpos(correo) = [ Nokogiri::HTML(correo.html_part.body.decoded).text.squish, correo.text_part.body.decoded.squish ]
end
