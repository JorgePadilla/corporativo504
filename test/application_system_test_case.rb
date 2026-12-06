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

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ] do |opciones|
    opciones.add_option("goog:loggingPrefs", { browser: "ALL" }) # consola del navegador en las pruebas
  end
end
