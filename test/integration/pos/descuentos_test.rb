require "test_helper"

# Límite de descuento con autorización por PIN (docs/DECISIONES.md, 22 de diciembre de 2026): la pantalla de venta,
# "Mi PIN de autorización" y la configuración del admin.
class PosDescuentosTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @caja = cajas(:caja1) # sesión abierta de la cajera
    sin_tenant { @empresa.update!(descuento_libre_pct: 50) }
  end

  def cobrar(descuento, **extra)
    post pos_cobros_path(@caja), params: { lineas: [ { producto_id: productos(:arroz).id, cantidad: "1", descuento: descuento } ],
                                           forma: "efectivo", efectivo_recibido: "100", serie_vista: "0", **extra }
  end

  def facturas = sin_tenant { Factura.count }
  def poner_pin!(usuario, pin = "4821") = usuarios(usuario).update!(pin: pin, pin_confirmation: pin)

  test "la cajera pasa del límite: la pantalla pide quién autoriza y su PIN; con el PIN cobra" do
    poner_pin!(:supervisor)
    iniciar_sesion(usuarios(:cajero))

    assert_no_difference(-> { facturas }) { cobrar("5") }
    assert_response :unprocessable_entity
    assert_select "#pos-autorizacion-descuento", text: /Arroz Progreso 1 lb: descuento de L 5.00,\s+sin autorización hasta\s+L 0.97/
    assert_select "#pos-autoriza option[value=?]", usuarios(:supervisor).id.to_s
    assert_select "#pos-autoriza option[value=?]", usuarios(:cajero).id.to_s, count: 0
    assert_select "#pos-autoriza option[value=?]", usuarios(:bodeguero).id.to_s, count: 0
    assert_select "input#pos-pin[name=pin][inputmode=numeric][autocomplete=off]"

    assert_difference(-> { facturas }, 1) { cobrar("5", autoriza_id: usuarios(:supervisor).id, pin: "4821") }
    assert_response :see_other
    factura = sin_tenant { Factura.order(:id).last }
    assert_equal usuarios(:supervisor), sin_tenant { AutorizacionDescuento.find_by!(factura: factura).autorizado_por }

    iniciar_sesion(usuarios(:admin))
    get fiscal_factura_path(factura)
    assert_select "#descuento-autorizado", text: /Descuento autorizado por\s+#{usuarios(:supervisor).nombre}/
  end

  test "PIN incorrecto: vuelve a pedirlo con el autorizador escogido y no cobra" do
    poner_pin!(:supervisor)
    iniciar_sesion(usuarios(:cajero))
    assert_no_difference(-> { facturas }) { cobrar("5", autoriza_id: usuarios(:supervisor).id, pin: "1111") }
    assert_response :unprocessable_entity
    assert_match "PIN incorrecto", flash[:alert]
    assert_select "#pos-autoriza option[selected][value=?]", usuarios(:supervisor).id.to_s
    assert_select "input#pos-pin:not([value])"
  end

  test "dentro del límite cobra sin pedir nada" do
    iniciar_sesion(usuarios(:cajero))
    assert_difference(-> { facturas }, 1) { cobrar("0.97") }
    assert_response :see_other
  end

  test "el autorizador de otra empresa no se encuentra aunque mande su id" do
    poner_pin!(:cajero_segunda)
    iniciar_sesion(usuarios(:cajero))
    assert_no_difference(-> { facturas }) { cobrar("5", autoriza_id: usuarios(:cajero_segunda).id, pin: "4821") }
    assert_response :unprocessable_entity
    assert_select "#pos-autoriza option[value=?]", usuarios(:cajero_segunda).id.to_s, count: 0
  end

  test "Mi PIN: el supervisor lo pone con su contraseña; el cajero no entra" do
    iniciar_sesion(usuarios(:supervisor))
    get pos_root_path
    assert_select "a#enlace-mi-pin[href=?]", pos_pin_path
    get pos_pin_path
    assert_response :success

    patch pos_pin_path, params: { usuario: { pin: "4821", pin_confirmation: "4821", clave_actual: "mala" } }
    assert_response :unprocessable_content
    refute_predicate usuarios(:supervisor).reload, :pin?

    patch pos_pin_path, params: { usuario: { pin: "48", pin_confirmation: "48", clave_actual: SesionHelper::CLAVE } }
    assert_response :unprocessable_content

    patch pos_pin_path, params: { usuario: { pin: "4821", pin_confirmation: "4821", clave_actual: SesionHelper::CLAVE } }
    assert_redirected_to pos_pin_path
    assert_equal :ok, usuarios(:supervisor).reload.verificar_pin("4821")

    iniciar_sesion(usuarios(:cajero))
    get pos_root_path
    assert_select "a#enlace-mi-pin", count: 0
    get pos_pin_path
    assert_response :forbidden
    patch pos_pin_path, params: { usuario: { pin: "4821", pin_confirmation: "4821", clave_actual: SesionHelper::CLAVE } }
    assert_response :forbidden
  end

  test "Descuentos (admin): pone o apaga el porcentaje y ve quién tiene PIN; el supervisor no entra" do
    poner_pin!(:supervisor)
    iniciar_sesion(usuarios(:admin))
    get admin_descuentos_path
    assert_response :success
    assert_select "#autorizadores li", text: /#{usuarios(:supervisor).nombre}.*Con PIN/m
    assert_select "#ejemplo-descuentos", text: /hasta\s+L 32.49/

    patch admin_descuentos_path, params: { empresa: { descuento_libre_pct: "30" } }
    assert_redirected_to admin_descuentos_path
    assert_equal 30, sin_tenant { @empresa.reload.descuento_libre_pct }

    patch admin_descuentos_path, params: { empresa: { descuento_libre_pct: "150" } }
    assert_response :unprocessable_content
    patch admin_descuentos_path, params: { empresa: { descuento_libre_pct: "" } }
    assert_nil sin_tenant { @empresa.reload.descuento_libre_pct }, "vacío apaga la regla"

    iniciar_sesion(usuarios(:supervisor))
    get admin_descuentos_path
    assert_response :forbidden
  end
end
