# Iniciar sesión en pruebas de integración y de sistema.
#
#   iniciar_sesion(usuarios(:cajero))                                   # una sola empresa
#   iniciar_sesion(usuarios(:dueno), empresa: empresas(:secundaria))    # escoge la empresa
#   cerrar_sesion
#
# Todas las fixtures de usuarios tienen la contraseña SesionHelper::CLAVE.
module SesionHelper
  CLAVE = "clave-de-prueba"

  module Integracion
    def iniciar_sesion(usuario, empresa: nil)
      post session_path, params: { email: usuario.email, password: CLAVE }
      assert_response :redirect, "No se pudo iniciar sesión como #{usuario.email}"
      return unless empresa

      patch seleccion_empresa_path, params: { empresa_id: empresa.id }
      assert_redirected_to root_path, "#{usuario.email} no pudo escoger #{empresa.razon_social}"
    end

    def cerrar_sesion
      delete session_path
    end
  end

  module Sistema
    def iniciar_sesion(usuario, empresa: nil)
      visit new_session_path
      fill_in "Correo", with: usuario.email
      fill_in "Contraseña", with: CLAVE
      click_on "Entrar"
      if empresa
        assert_text "Escoja la empresa"
        within("#empresas") { click_on empresa.nombre_visible }
      end
      assert_no_current_path new_session_path
    end

    def cerrar_sesion
      click_on "Salir"
    end
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) { include SesionHelper::Integracion }
ActiveSupport.on_load(:action_dispatch_system_test_case) { include SesionHelper::Sistema }
