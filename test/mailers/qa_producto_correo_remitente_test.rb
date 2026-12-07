require "test_helper"

# ApplicationMailer sigue con el remitente del generador ("from@example.com"): el correo de "Cambie su contraseña"
# sale de un dominio que no existe (spam o rebote) y no dice de quién viene.
class QaProductoCorreoRemitenteTest < ActionMailer::TestCase
  test "el correo de cambio de contraseña no sale de from@example.com" do
    correo = PasswordsMailer.reset(usuarios(:cajero))
    assert_not_includes correo.from, "from@example.com"
  end
end
