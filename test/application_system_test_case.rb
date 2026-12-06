require "test_helper"

# Chrome 158 + Capybara 3.40: Storage.clearDataForOrigin falla con "* is not a valid URL" al
# limpiar la sesión entre pruebas. Se cae a borrar las cookies, que es lo que la app necesita.
module ChromeResetCompat
  def execute_cdp(cmd, **args)
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    raise unless cmd == "Storage.clearDataForOrigin"

    browser.manage.delete_all_cookies
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetCompat)

# fill_in, click_on, check... encuentran también por aria-label (botones de solo ícono, campos sin <label>).
Capybara.enable_aria_label = true

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ] do |opciones|
    opciones.add_option("goog:loggingPrefs", { browser: "ALL" }) # consola del navegador en las pruebas
  end

  # La consola vive en el navegador, no en la sesión de Capybara: lo que dejó la prueba anterior (p. ej. un 422
  # a propósito, que Chrome registra como SEVERE) se descarta al empezar. Cada prueba lee solo lo suyo con
  # page.driver.browser.logs.get(:browser) (o consola_del_navegador / errores_de_consola).
  setup { consola_del_navegador }

  # Lee y vacía la consola del navegador (cada lectura devuelve solo lo nuevo).
  def consola_del_navegador = page.driver.browser.logs.get(:browser)

  # Mensajes SEVERE de la consola desde la última lectura.
  def errores_de_consola_del_navegador
    consola_del_navegador.select { |entrada| entrada.level == "SEVERE" }.map(&:message)
  end
end
