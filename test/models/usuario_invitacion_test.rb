require "test_helper"

# Estado "Pendiente" y token de invitación (docs/DECISIONES.md, 9 de diciembre de 2026).
class UsuarioInvitacionTest < ActiveSupport::TestCase
  def nuevo(**atributos) = Usuario.new(nombre: "Nueva", email: "nueva-#{SecureRandom.hex(3)}@ejemplo.test", **atributos)

  test "una contraseña escogida marca clave_creada_at" do
    usuario = nuevo(password: "clave-segura-1")
    usuario.save!
    assert_not usuario.pendiente_de_invitacion?
    assert_in_delta Time.current, usuario.clave_creada_at, 2.seconds
  end

  test "la clave al azar deja la cuenta pendiente, y crear la contraseña después la marca" do
    usuario = nuevo
    usuario.clave_al_azar!
    usuario.save!
    assert usuario.pendiente_de_invitacion?

    usuario.update!(password: "clave-segura-1", password_confirmation: "clave-segura-1")
    assert_not usuario.pendiente_de_invitacion?
  end

  test "guardar otros campos no toca clave_creada_at" do
    usuario = nuevo
    usuario.clave_al_azar!
    usuario.save!
    usuario.update!(nombre: "Otra")
    assert usuario.reload.pendiente_de_invitacion?
  end

  test "el enlace de invitación vale 72 horas" do
    usuario = nuevo
    usuario.clave_al_azar!
    usuario.save!
    token = usuario.generate_token_for(:invitacion)

    travel 71.hours do
      assert_equal usuario, Usuario.find_by_token_for(:invitacion, token)
    end
    travel 73.hours do
      assert_nil Usuario.find_by_token_for(:invitacion, token)
    end
  end

  test "el enlace de invitación deja de servir al crear la contraseña" do
    usuario = nuevo
    usuario.clave_al_azar!
    usuario.save!
    token = usuario.generate_token_for(:invitacion)

    usuario.update!(password: "clave-segura-1")
    assert_nil Usuario.find_by_token_for(:invitacion, token)
  end

  test "los usuarios de las fixtures ya crearon su contraseña" do
    assert_not usuarios(:cajero).pendiente_de_invitacion?
  end
end
