require "application_system_test_case"

# Límite de descuento en la caja (docs/DECISIONES.md, 22 de diciembre de 2026): la cajera pasa del límite, la pantalla
# pide quién autoriza, el supervisor escribe su PIN y se cobra.
class PosDescuentoAutorizadoSistemaTest < ApplicationSystemTestCase
  include PosConsolaLimpia # el cobro rechazado (422) no ensucia la consola de la prueba siguiente

  test "cajera → descuento sobre el límite → PIN del supervisor → factura" do
    sin_tenant { empresas(:principal).update!(descuento_libre_pct: 50) }
    usuarios(:supervisor).update!(pin: "4821", pin_confirmation: "4821")

    iniciar_sesion(usuarios(:cajero))
    visit pos_venta_path(cajas(:caja1))
    find("button[aria-label='Agregar Arroz Progreso 1 lb']").click
    within(find("#pos-lineas [data-linea]", text: "Arroz")) { click_on "Descuento" }
    find("input[aria-label='Descuento de Arroz Progreso 1 lb']").fill_in(with: "5\t")
    click_on "Exacto"
    click_on "COBRAR L 16.50"

    within("#pos-autorizacion-descuento") do
      assert_text "Este descuento necesita autorización"
      assert_text "sin autorización hasta L 0.97"
      select usuarios(:supervisor).nombre, from: "Autoriza"
      fill_in "PIN", with: "4821"
    end
    assert_selector "#pos-total", text: "L 16.50" # el carrito volvió con el descuento
    click_on "COBRAR L 16.50"

    assert_selector "#venta-lista-numero", text: "000-001-01-00000001"
    assert_equal usuarios(:supervisor), sin_tenant { AutorizacionDescuento.sole.autorizado_por }
  end
end
