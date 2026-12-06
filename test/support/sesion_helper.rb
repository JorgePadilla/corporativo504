# Iniciar sesión en pruebas de integración y de sistema.
#
#   iniciar_sesion(usuarios(:cajero))                                   # una sola empresa
#   iniciar_sesion(usuarios(:dueno), empresa: empresas(:secundaria))    # escoge la empresa
#   cerrar_sesion
#
# Todas las fixtures de usuarios tienen la contraseña SesionHelper::CLAVE.
# iniciar_sesion falla (Minitest::Assertion "No se pudo iniciar sesión ...") si el login se rechaza:
# la prueba nunca sigue sin sesión creyendo que la tiene.
module SesionHelper
  CLAVE = "clave-de-prueba"

  module Integracion
    def iniciar_sesion(usuario, empresa: nil)
      post session_path, params: { email: usuario.email, password: CLAVE }
      rechazo = "No se pudo iniciar sesión como #{usuario.email}"
      assert_response :redirect, rechazo
      refute_equal new_session_url, response.location, "#{rechazo}: el login lo devolvió a la pantalla de entrada"
      assert cookies[:session_id].present?, "#{rechazo}: no quedó la cookie de sesión"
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
      # El login rechazado vuelve a la pantalla de entrada con el aviso.
      unless has_no_current_path?(new_session_path) && has_no_text?("Correo o contraseña incorrectos")
        flunk "No se pudo iniciar sesión como #{usuario.email}"
      end
      return unless empresa

      assert_text "Escoja la empresa"
      within("#empresas") { click_on empresa.nombre_visible }
      assert_selector "#empresa-activa", text: empresa.nombre_visible
    end

    def cerrar_sesion
      click_on "Salir"
    end
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) { include SesionHelper::Integracion }
ActiveSupport.on_load(:action_dispatch_system_test_case) { include SesionHelper::Sistema }
