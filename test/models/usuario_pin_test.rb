require "test_helper"

# Usuario::PinAutorizacion: PIN de 4 a 6 dígitos con bloqueo por intentos fallidos.
class UsuarioPinTest < ActiveSupport::TestCase
  setup { @usuario = usuarios(:supervisor) }

  def poner_pin!(pin = "4821") = @usuario.update!(pin: pin, pin_confirmation: pin)

  test "sin PIN no autoriza" do
    refute_predicate @usuario, :pin?
    assert_equal :sin_pin, @usuario.verificar_pin("4821")
  end

  test "de 4 a 6 dígitos, con confirmación; se guarda cifrado" do
    %w[123 1234567 12a4].each do |malo|
      @usuario.assign_attributes(pin: malo, pin_confirmation: malo)
      refute @usuario.valid?, malo
    end
    @usuario.assign_attributes(pin: "1234", pin_confirmation: "4321")
    refute @usuario.valid?
    poner_pin!("482193")
    assert_predicate @usuario.reload, :pin?
    refute_includes @usuario.pin_digest, "482193"
  end

  test "correcto, incorrecto y bloqueo a los 5 intentos fallidos por 15 minutos" do
    poner_pin!
    assert_equal :ok, @usuario.verificar_pin("4821")
    4.times { assert_equal :incorrecto, @usuario.verificar_pin("0000") }
    assert_equal 4, @usuario.reload.pin_intentos_fallidos
    assert_equal :bloqueado, @usuario.verificar_pin("0000")
    assert_equal :bloqueado, @usuario.verificar_pin("4821"), "bloqueado: ni el correcto pasa"
    travel 16.minutes do
      assert_equal :ok, @usuario.verificar_pin("4821")
    end
  end

  test "uno correcto reinicia los intentos fallidos" do
    poner_pin!
    2.times { @usuario.verificar_pin("9999") }
    assert_equal :ok, @usuario.verificar_pin("4821")
    assert_equal 0, @usuario.reload.pin_intentos_fallidos
  end
end
