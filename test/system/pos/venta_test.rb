require "application_system_test_case"

# Venta en la caja de punta a punta en el navegador: escáner, tarjetas, media libra, cantidad manual,
# descuento, efectivo y vuelto, COBRAR (un solo envío) y el panel "Venta lista".
class PosVentaSistemaTest < ApplicationSystemTestCase
  include PosConsolaLimpia # el cobro rechazado (422) no ensucia la consola de la prueba siguiente

  setup do
    @caja = cajas(:caja1)
  end

  def linea(nombre) = find("#pos-lineas [data-linea]", text: nombre)

  # Los botones de ícono se nombran con aria-label (Capybara no lo usa en click_on por omisión).
  def tocar(etiqueta) = find("button[aria-label='#{etiqueta}']").click
  def campo(etiqueta) = find("input[aria-label='#{etiqueta}']")

  test "COBRAR emite la factura directo aunque la tienda conserve la llave demo vieja (el modo demo se quitó)" do
    sin_tenant { tiendas(:centro).update_columns(modulos: tiendas(:centro).modulos.merge("demo" => true)) }
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Arroz Progreso 1 lb"
    click_on "Exacto"
    click_on "COBRAR L 21.50"

    assert_selector "#venta-lista-numero", text: "000-001-01-00000001"
    assert_no_selector "#demo"
    assert_no_text "¿Es una venta demo?"
    assert_equal 1, sin_tenant { Factura.count }
  end

  test "la cajera escanea, agrega por libra, aplica un descuento, cobra en efectivo y ve el vuelto" do
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    assert_selector "h1", text: "Caja 1"
    assert_button "COBRAR L 0.00", disabled: true

    # Escáner: el código exacto + Enter agrega el producto solo.
    fill_in "Buscar producto o escanear código", with: productos(:arroz).codigo
    find_field("Buscar producto o escanear código").send_keys(:enter)
    assert_selector "#pos-lineas [data-linea]", text: "Arroz Progreso 1 lb"
    assert_field "Buscar producto o escanear código", with: ""

    # Tarjeta por libra: media libra por toque.
    tocar "Agregar Frijol rojo (libra)"
    tocar "Agregar media libra de Frijol rojo (libra)"
    tocar "Agregar media libra de Frijol rojo (libra)"
    assert_selector("input[aria-label='Cantidad de Frijol rojo (libra)']") { |entrada| entrada.value == "1.5" }

    # Cantidad manual (Cantidad: punto decimal) y descuento por línea.
    campo("Cantidad de Arroz Progreso 1 lb").fill_in(with: "3\n")
    within(linea("Frijol rojo")) { click_on "Descuento" }
    campo("Descuento de Frijol rojo (libra)").fill_in(with: "2\t")
    assert_text "Descuento −L 2.00"

    total = 3 * 2_150 + (4_200 - 200) # L 104.50
    assert_selector "#pos-total", text: "L 104.50"

    # Efectivo recibido y vuelto.
    click_on "L 200"
    assert_selector "#pos-vuelto", text: "L 95.50"

    click_on "COBRAR L 104.50"
    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_selector "#venta-lista-numero", text: "000-001-01-00000001"
    assert_selector "#venta-lista-total", text: "L 104.50"
    assert_selector "#venta-lista-vuelto", text: "L 95.50"

    factura = sin_tenant { Factura.sole }
    assert_equal total, factura.total_centavos
    assert_equal [ 3_000, 1_500 ], sin_tenant { factura.items.order(:id).pluck(:cantidad_milesimas) }
    assert_equal 20_000, sin_tenant { factura.pagos.sole.efectivo_recibido_centavos }

    click_on "Nueva venta"
    assert_no_selector "#venta-lista"
    assert_selector "#factura-siguiente", text: "000-001-01-00000002"
    assert_button "COBRAR L 0.00", disabled: true
  end

  test "efectivo que no alcanza deshabilita COBRAR; con tarjeta cobra" do
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Cerveza Salva Vida 355 ml"
    fill_in "Efectivo recibido", with: "10"
    assert_button "COBRAR L 30.00", disabled: true
    assert_selector "#pos-vuelto.text-error"

    find("label", text: "Tarjeta").click
    assert_field "Referencia (voucher o número de transferencia, opcional)"
    click_on "COBRAR L 30.00"
    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_text "Pago: Tarjeta"
    assert_equal "tarjeta", sin_tenant { Pago.sole.forma }
  end

  test "doble clic en COBRAR no duplica la factura" do
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Arroz Progreso 1 lb"
    boton = find_button("COBRAR L 21.50")
    page.execute_script("arguments[0].click(); arguments[0].click();", boton)
    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_equal 1, sin_tenant { Factura.count }
  end

  test "venta mayor de L 10,000: avisa que la identidad es obligatoria y el servidor la exige" do
    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(@caja)
    tocar "Agregar Cerveza Salva Vida 355 ml"
    campo("Cantidad de Cerveza Salva Vida 355 ml").fill_in(with: "340\n")
    assert_text "Venta mayor de L 10,000.00: el nombre y la identidad (o el RTN) son obligatorios."
    click_on "COBRAR L 10,200.00"
    assert_selector "#alert", text: "ingrese el nombre y el número de identidad"
    assert_equal 0, sin_tenant { Factura.count }

    # El carrito sigue ahí: se completa el cliente y se cobra.
    assert_selector "#pos-total", text: "L 10,200.00"
    fill_in "RTN o identidad", with: "0801-1990-12345"
    fill_in "Nombre del cliente", with: "Ana Martínez"
    click_on "COBRAR L 10,200.00"
    assert_selector "#venta-lista-titulo", text: "Venta lista"
    assert_equal "0801199012345", sin_tenant { Factura.sole.cliente_identidad }
  end
end
