require "test_helper"

class UsuarioTest < ActiveSupport::TestCase
  test "la contraseña necesita al menos 8 caracteres" do
    usuario = Usuario.new(nombre: "Nuevo", email: "nuevo@demo.test", password: "1234567")
    refute_predicate usuario, :valid?
    assert_includes usuario.errors.details[:password], { error: :too_short, count: 8 }

    usuario.password = "12345678"
    assert_predicate usuario, :valid?
  end

  test "cambiar otros campos no pide la contraseña" do
    usuario = usuarios(:admin)
    assert usuario.update(nombre: "Otro nombre")
    assert usuario.authenticate(SesionHelper::CLAVE)
  end

  test "desactivar a un usuario cierra todas sus sesiones" do
    usuario = usuarios(:admin)
    2.times { usuario.sesiones_usuario.create!(ip_address: "1.2.3.4", user_agent: "equipo") }
    otro = usuarios(:cajero).sesiones_usuario.create!(ip_address: "1.2.3.4", user_agent: "equipo")

    usuario.update!(activo: false)

    assert_equal 0, SesionUsuario.where(usuario: usuario).count
    assert SesionUsuario.exists?(otro.id), "las sesiones de otros usuarios no se tocan"
  end

  test "guardar otros campos no toca sus sesiones" do
    usuario = usuarios(:admin)
    sesion = usuario.sesiones_usuario.create!(ip_address: "1.2.3.4", user_agent: "equipo")

    usuario.update!(nombre: "Cambio")
    assert SesionUsuario.exists?(sesion.id)
  end
end
