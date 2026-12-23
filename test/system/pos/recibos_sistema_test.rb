require "application_system_test_case"

# Recibo sin CAI (docs/DECISIONES.md, 22 de diciembre de 2026): del carrito al recibo cobrado, y del recibo a su factura.
class PosRecibosSistemaTest < ApplicationSystemTestCase
  include PosConsolaLimpia

  setup do
    @caja = cajas(:caja1)
  end

  def tocar(etiqueta) = find("button[aria-label='#{etiqueta}']").click

  test "cobrar con recibo sin consumir CAI y después facturarlo desde Recibos" do
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    assert_button "Recibo (sin CAI)", disabled: true

    tocar "Agregar Arroz Progreso 1 lb"
    tocar "Agregar Arroz Progreso 1 lb"
    fill_in "Efectivo recibido", with: "50"
    click_on "Recibo (sin CAI)"

    assert_selector "#recibo-listo-titulo", text: "Recibo cobrado"
    assert_selector "#recibo-listo-numero", text: "R-000-001-00000001"
    assert_selector "#recibo-listo-vuelto", text: "Vuelto L 7.00"
    assert_equal 0, sin_tenant { Factura.count }

    click_on "Nueva venta"
    assert_no_selector "#recibo-listo"
    assert_selector "#factura-siguiente", text: "000-001-01-00000001" # la serie del SAR sigue intacta

    click_on "Recibos"
    assert_selector "h1", text: "Recibos"
    click_on "R-000-001-00000001"
    fill_in "RTN o identidad (opcional)", with: "0801-9005-123499"
    fill_in "Nombre o razón social (opcional)", with: "Transporte del Atlántico, S.A."
    click_on "Facturar recibo"

    assert_text "quedó facturado con la factura 000-001-01-00000001"
    recibo = sin_tenant { Recibo.sole }
    factura = sin_tenant { Factura.sole }
    assert_predicate recibo, :estado_facturado?
    assert_equal factura.id, recibo.factura_id
    assert_equal 4_300, factura.total_centavos
    assert_equal "08019005123499", factura.cliente_rtn
  end
end
