require "application_system_test_case"

class PosCotizacionesSistemaTest < ApplicationSystemTestCase
  include PosConsolaLimpia

  setup do
    @caja = cajas(:caja1)
    # El demo está activo por defecto: se apaga explícitamente (sin tocar los demás módulos) para que esta
    # prueba siga cobrando sin el modal.
    sin_tenant { tiendas(:centro).update_columns(modulos: tiendas(:centro).modulos.merge("demo" => false)) }
  end

  def tocar(etiqueta) = find("button[aria-label='#{etiqueta}']").click

  test "guardar cotización con RTN sin consumir CAI y luego facturarla desde Cotizaciones" do
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)

    assert_selector "#factura-siguiente", text: "000-001-01-00000001"
    assert_button "Guardar cotización (sin CAI)", disabled: true

    tocar "Agregar Arroz Progreso 1 lb"
    tocar "Agregar Arroz Progreso 1 lb"

    # Modo Con RTN: deshabilita cobrar y cotizar hasta completar RTN (14 dígitos) y razón social.
    within("#pos-tipo-cliente") { find("label", text: "Con RTN").click }
    assert_text "Con RTN: ingrese un RTN válido de 14 dígitos."
    assert_button "COBRAR L 43.00", disabled: true
    assert_button "Guardar cotización (sin CAI)", disabled: true

    fill_in "RTN o identidad", with: "0801-9005-123499"
    fill_in "Nombre del cliente", with: "Transporte del Atlántico, S.A."
    assert_button "Guardar cotización (sin CAI)", disabled: false

    # Aunque el efectivo recibido no alcance para cobrar, la cotización sí se puede guardar.
    fill_in "Efectivo recibido", with: "10"
    assert_button "COBRAR L 43.00", disabled: true
    click_on "Guardar cotización (sin CAI)"

    assert_selector "#cotizacion-lista-titulo", text: "Cotización guardada"
    assert_selector "#cotizacion-lista-numero", text: "COT-000001"
    assert_selector "#cotizacion-lista-total", text: "L 43.00"
    assert_equal 0, sin_tenant { Factura.count }

    click_on "Nueva venta"
    assert_no_selector "#cotizacion-lista"
    # La serie CAI sigue intacta en la factura 1.
    assert_selector "#factura-siguiente", text: "000-001-01-00000001"

    # El cliente regresa a confirmar la compra: se carga desde Cotizaciones y se factura.
    click_on "Cotizaciones"
    assert_selector "h1", text: "Cotizaciones"
    assert_text "COT-000001"
    click_on "Facturar"

    assert_selector "#cotizacion-activa", text: "Facturando cotización COT-000001"
    assert_selector "#pos-total", text: "L 43.00"
    click_on "COBRAR L 43.00"

    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_selector "#venta-lista-numero", text: "000-001-01-00000001"

    cotizacion = sin_tenant { Cotizacion.sole }
    factura = sin_tenant { Factura.sole }
    assert cotizacion.estado_facturada?
    assert_equal factura.id, cotizacion.factura_id
    assert_equal "08019005123499", factura.cliente_rtn
  end
end
