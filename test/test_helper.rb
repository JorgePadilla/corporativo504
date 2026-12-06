ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

# Ayudantes compartidos (fundación): test/support/*.rb. Ver docs/CONTRATOS.md.
Dir[File.expand_path("support/**/*.rb", __dir__)].sort.each { |archivo| require archivo }

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Tablas cuyo modelo Rails no adivina por el nombre del archivo de fixtures.
    set_fixture_class sesiones_caja: SesionCaja, sesiones_usuario: SesionUsuario,
                      movimientos_inventario: MovimientoInventario, movimientos_caja: MovimientoCaja,
                      series_documento: SerieDocumento, cai_rangos: CaiRango, factura_items: FacturaItem

    include TenantHelper
    include QaFinalHelper
    include DocumentosHelper
  end
end
