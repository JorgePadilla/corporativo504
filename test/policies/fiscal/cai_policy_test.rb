require "test_helper"

# Fiscal::CaiPolicy (página de salud del CAI) y FacturaPolicy#notas_credito? (pantalla para escoger la factura):
# admin y supervisor; cajero y bodeguero, acceso denegado.
class FiscalCaiPolicyTest < ActiveSupport::TestCase
  def politica(clase, membresia, registro) = con_tenant(empresas(:principal)) { clase.new(membresias(membresia), registro) }

  test "salud del CAI: admin y supervisor; cajero y bodeguero no" do
    %i[admin supervisor].each { |m| assert politica(Fiscal::CaiPolicy, m, :cai).index?, m }
    %i[cajero bodeguero].each { |m| refute politica(Fiscal::CaiPolicy, m, :cai).index?, m }
    refute Fiscal::CaiPolicy.new(nil, :cai).index?, "sin membresía"
  end

  test "escoger factura para nota de crédito: admin y supervisor; cajero y bodeguero no" do
    %i[admin supervisor].each { |m| assert politica(FacturaPolicy, m, Factura).notas_credito?, m }
    %i[cajero bodeguero].each { |m| refute politica(FacturaPolicy, m, Factura).notas_credito?, m }
  end
end
