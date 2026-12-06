# Pruebas de sistema del frente pos: al terminar cada prueba se vacía la consola del navegador.
# Algunas pruebas provocan un 422 a propósito (cobro rechazado) y Chrome lo registra como SEVERE
# ("Failed to load resource: ... 422"). El registro vive en el navegador, no en la sesión de Capybara: sin vaciarlo,
# lo hereda la prueba siguiente (p. ej. JavascriptTest, que exige la consola sin errores).
#
#   class PosVentaSistemaTest < ApplicationSystemTestCase
#     include PosConsolaLimpia
#   end
module PosConsolaLimpia
  extend ActiveSupport::Concern

  included do
    teardown { vaciar_consola_del_navegador }
  end

  def vaciar_consola_del_navegador = page.driver.browser.logs.get(:browser)

  def errores_de_consola
    vaciar_consola_del_navegador.select { |entrada| entrada.level == "SEVERE" }.map(&:message)
  end
end
