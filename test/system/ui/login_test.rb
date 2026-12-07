require "application_system_test_case"

# Frente ui: login con el tema Vidrio Claro, animación corta y "reducir movimiento".
class LoginUiTest < ApplicationSystemTestCase
  test "login: ilustración, aviso con sacudida al fallar y entrada al panel" do
    errores_de_consola # descarta lo que quedó de pruebas anteriores en el mismo navegador
    visit new_session_path

    assert_selector "h1", text: "Iniciar sesión"
    assert_selector "#marca-sesion img[data-ilustracion='store-discount-open']"
    assert ilustracion_cargada?("#marca-sesion img"), "la ilustración del login no cargó"

    fill_in "Correo", with: usuarios(:admin).email
    fill_in "Contraseña", with: "equivocada"
    click_on "Entrar"

    assert_selector "#alert.animate-sacude[role=alert]", text: "Correo o contraseña incorrectos."
    assert_current_path new_session_path

    fill_in "Correo", with: usuarios(:admin).email
    fill_in "Contraseña", with: SesionHelper::CLAVE
    click_on "Entrar"

    assert_selector "#empresa-activa", text: empresas(:principal).nombre_visible
    assert_respuesta_aislada(empresas(:secundaria).nombre_visible)
    assert_empty errores_de_consola
  end

  test "con el teclado: correo, Tab, contraseña y Enter entra" do
    visit new_session_path

    find_field("Correo").send_keys(usuarios(:admin).email, :tab)
    assert_equal "password", page.evaluate_script("document.activeElement.name"), "Tab desde el correo no llegó a la contraseña"

    page.driver.browser.switch_to.active_element.send_keys(SesionHelper::CLAVE, :enter)
    assert_selector "#empresa-activa", text: empresas(:principal).nombre_visible
  end

  test "mostrar y ocultar la contraseña" do
    visit new_session_path
    fill_in "Contraseña", with: "secreta-123"

    campo = find_field("Contraseña")
    assert_equal "password", campo[:type]

    find("button[aria-label='Mostrar contraseña']").click
    assert_selector "button[aria-pressed=true][aria-label='Ocultar contraseña']"
    assert_equal "text", campo[:type]
    assert_equal "secreta-123", campo.value

    find("button[aria-label='Ocultar contraseña']").click
    assert_equal "password", campo[:type]
  end

  test "la animación de entrada es corta y se apaga con reducir movimiento" do
    visit new_session_path
    assert_equal "entra", estilo(".tarjeta-vidrio", "animationName")
    assert_operator duracion(".tarjeta-vidrio"), :<=, 0.6, "la entrada del login debe ser corta"
    assert_equal "sacude", animacion_de_clase("animate-sacude")
    assert_equal "0.1s", estilo("#marca-sesion img", "animationDelay"), "el escalonado (retraso-2) no aplica"
    assert_equal "0.2s", estilo("#login .retraso-4", "animationDelay")

    reducir_movimiento!
    visit new_session_path
    assert_equal "none", estilo(".tarjeta-vidrio", "animationName")
    assert_equal "none", estilo("#marca-sesion img", "animationName")
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
  end

  private
    def ilustracion_cargada?(selector)
      page.evaluate_script("(function(){ var i = document.querySelector(#{selector.to_json}); return !!i && i.complete && i.naturalWidth > 0; })()")
    end

    def estilo(selector, propiedad)
      page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json}))[#{propiedad.to_json}]")
    end

    def duracion(selector)
      estilo(selector, "animationDuration").split(",").map(&:to_f).max
    end

    # Nombre de la animación de una clase utilitaria, en un elemento de prueba.
    def animacion_de_clase(clase)
      page.evaluate_script(<<~JS)
        (function(){
          var e = document.createElement("div"); e.className = #{clase.to_json}; document.body.appendChild(e);
          var nombre = getComputedStyle(e).animationName; e.remove(); return nombre;
        })()
      JS
    end

    def reducir_movimiento!
      page.driver.browser.execute_cdp("Emulation.setEmulatedMedia",
                                      features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    end

    def errores_de_consola
      page.driver.browser.logs.get(:browser).select { |entrada| entrada.level == "SEVERE" }.map(&:message)
    end
end
