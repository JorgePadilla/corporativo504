require "test_helper"

# Correos de invitación (frente correo-invitaciones): HTML y texto, quién invita y el enlace de 72 horas.
class InvitacionesMailerTest < ActionMailer::TestCase
  setup do
    @usuario = Usuario.new(nombre: "Nora Nueva", email: "nora@principal.test")
    @usuario.clave_al_azar!
    @usuario.save!
  end

  test "bienvenida: asunto, quién invita, botón Crear mi contraseña con el enlace y la vigencia" do
    correo = InvitacionesMailer.bienvenida(@usuario, empresas(:principal), usuarios(:admin))

    assert_equal [ "nora@principal.test" ], correo.to
    assert_equal "Lo invitaron a #{empresas(:principal).nombre_visible} en #{Rails.configuration.x.app_name}", correo.subject
    [ correo.html_part.decoded, correo.text_part.decoded ].each do |cuerpo|
      assert_includes cuerpo, "Ana Admin"
      assert_includes cuerpo, "El enlace vale 72 horas; si vence, pida que se lo reenvíen."
    end
    assert_includes correo.html_part.decoded, "Crear mi contraseña"

    token = correo.text_part.decoded[%r{/invitacion/([^/\s]+)/edit}, 1]
    assert_equal @usuario, Usuario.find_by_token_for(:invitacion, token)
    assert_includes correo.html_part.decoded, "/invitacion/#{token}/edit"
  end

  test "bienvenida sin quién invita no falla" do
    correo = InvitacionesMailer.bienvenida(@usuario, empresas(:principal), nil)
    assert_includes correo.text_part.decoded, "Lo invitaron a trabajar en #{empresas(:principal).nombre_visible}"
  end

  test "agregado: aviso de seguridad sin enlace" do
    correo = InvitacionesMailer.agregado(usuarios(:cajero_segunda), empresas(:principal), usuarios(:admin))

    assert_equal [ usuarios(:cajero_segunda).email ], correo.to
    assert_equal "Lo agregaron a #{empresas(:principal).nombre_visible} en #{Rails.configuration.x.app_name}", correo.subject
    [ correo.html_part.decoded, correo.text_part.decoded ].each do |cuerpo|
      assert_includes cuerpo, "Ana Admin"
      assert_includes cuerpo, "lo agregó a"
      assert_includes cuerpo, "si no lo esperaba, avise a su administrador"
      assert_no_match %r{/invitacion/|/contrasena/}, cuerpo
    end
  end
end
