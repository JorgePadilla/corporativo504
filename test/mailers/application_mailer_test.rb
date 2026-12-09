require "test_helper"

class ApplicationMailerTest < ActionMailer::TestCase
  test "sale de no-responder@corporativo504.com, el dominio verificado en Resend" do
    correo = PasswordsMailer.reset(usuarios(:cajero))
    assert_equal [ "no-responder@corporativo504.com" ], correo.from
  end

  test "el diseño lleva el pie de no responder, en HTML y en texto" do
    correo = PasswordsMailer.reset(usuarios(:cajero))
    assert_includes correo.html_part.body.to_s, "no lo responda"
    assert_includes correo.text_part.body.to_s, "no lo responda"
  end

  test "los fallos pasajeros de red se reintentan" do
    manejadores = ActionMailer::MailDeliveryJob.rescue_handlers.map(&:first)
    assert_includes manejadores, "Net::OpenTimeout"
    assert_includes manejadores, "Net::SMTPServerBusy"
  end
end
