require "test_helper"
require Rails.root.join("test/mailers/previews/suscripciones_mailer_preview")
require Rails.root.join("test/mailers/previews/plataforma_mailer_preview")

# Las vistas previas de /rails/mailers de los avisos y del resumen abren (HTML y texto) con los datos de la base.
class PreviewsAvisosTest < ActionMailer::TestCase
  test "cada vista previa arma su correo en HTML y en texto" do
    { SuscripcionesMailerPreview => %i[por_vencer_pagada por_vencer_prueba vence_hoy vencida_pagada vencida_prueba],
      PlataformaMailerPreview => %i[resumen_diario] }.each do |preview, metodos|
      metodos.each do |metodo|
        correo = preview.new.public_send(metodo)
        assert correo.subject.present?, metodo
        assert correo.html_part.body.decoded.present?, metodo
        assert correo.text_part.body.decoded.present?, metodo
      end
    end

    assert_includes PlataformaMailerPreview.new.resumen_diario.text_part.body.decoded, "PasswordsMailer#reset a "
  end
end
