require "test_helper"

# Ventas::Cobrar con el límite de descuento encendido (empresas.descuento_libre_pct): el cajero descuenta hasta el % de
# la ganancia; más, con el PIN de un admin o supervisor; nunca menos de L 1.00 por unidad (docs/DECISIONES.md,
# 22 de diciembre de 2026).
#
# Arroz: L 21.50 con ISV 15 %, costo L 17.00 → base L 18.70, ganancia L 1.70; al 50 %, libre ⌊170 × 50 × 115 / 10_000⌋ = L 0.97.
class PosDescuentoAutorizadoTest < ActiveSupport::TestCase
  LIBRE = 97

  setup do
    @empresa = empresas(:principal)
    sin_tenant { @empresa.update!(descuento_libre_pct: 50) }
    @sesion = sesiones_caja(:abierta) # Caja 1, Tienda Centro, la cajera
  end

  def poner_pin!(usuario, pin = "4821") = usuarios(usuario).update!(pin: pin, pin_confirmation: pin)

  def cobrar!(descuento, usuario: usuarios(:cajero), sesion: @sesion, producto: productos(:arroz), **opciones)
    Ventas::Cobrar.new(sesion_caja: sesion, usuario: usuario).cobrar!(
      lineas: [ { producto: producto, cantidad_milesimas: 1_000, descuento_centavos: descuento } ], forma: :efectivo, **opciones
    )
  end

  def facturas = sin_tenant { Factura.count }
  def autorizaciones = sin_tenant { AutorizacionDescuento.count }

  test "el cajero descuenta hasta el límite libre sin autorización" do
    factura = cobrar!(LIBRE).factura
    assert_equal 2_150 - LIBRE, factura.total_centavos
    assert_equal 0, autorizaciones
  end

  test "más del límite sin autorización: no cobra y dice hasta cuánto" do
    error = assert_no_difference(-> { facturas }) do
      assert_raises(Ventas::DescuentoRequiereAutorizacion) { cobrar!(LIBRE + 1) }
    end
    assert_equal [ productos(:arroz) ], error.lineas.map(&:producto)
    assert_match "sin autorización hasta L 0.97", error.message
  end

  test "un supervisor de la tienda lo autoriza con su PIN y queda registrado" do
    poner_pin!(:supervisor)
    factura = cobrar!(1_500, autorizador: usuarios(:supervisor), pin: "4821").factura
    autorizacion = sin_tenant { AutorizacionDescuento.find_by!(factura: factura) }
    assert_equal usuarios(:supervisor), autorizacion.autorizado_por
    assert_equal usuarios(:cajero), autorizacion.usuario
    assert_equal 50, autorizacion.porcentaje
    assert_equal @empresa.id, autorizacion.empresa_id
  end

  test "con autorización se puede vender bajo costo, pero no dejar menos de L 1.00 por unidad" do
    poner_pin!(:supervisor)
    assert_equal 100, cobrar!(2_050, autorizador: usuarios(:supervisor), pin: "4821").factura.total_centavos
    error = assert_raises(Ventas::Error) { cobrar!(2_051, usuario: usuarios(:admin)) }
    refute_kind_of Ventas::DescuentoRequiereAutorizacion, error
    assert_match "lo más que se puede descontar es L 20.50", error.message
  end

  test "PIN incorrecto: no cobra y el intento queda contado" do
    poner_pin!(:supervisor)
    error = assert_no_difference(-> { facturas }) do
      assert_raises(Ventas::DescuentoRequiereAutorizacion) { cobrar!(500, autorizador: usuarios(:supervisor), pin: "0000") }
    end
    assert_match "PIN incorrecto", error.message
    assert_equal 1, usuarios(:supervisor).reload.pin_intentos_fallidos
  end

  test "sin PIN o con el PIN bloqueado no autoriza" do
    assert_match "todavía no tiene PIN",
                 assert_raises(Ventas::DescuentoRequiereAutorizacion) { cobrar!(500, autorizador: usuarios(:supervisor), pin: "4821") }.message
    poner_pin!(:supervisor)
    usuarios(:supervisor).update_columns(pin_bloqueado_hasta: 10.minutes.from_now)
    assert_match "bloqueado",
                 assert_raises(Ventas::DescuentoRequiereAutorizacion) { cobrar!(500, autorizador: usuarios(:supervisor), pin: "4821") }.message
  end

  test "un cajero o bodeguero no autoriza, aunque tenga PIN" do
    %i[bodeguero cajero].each do |quien|
      poner_pin!(quien)
      assert_raises(Ventas::DescuentoRequiereAutorizacion, quien.to_s) { cobrar!(500, autorizador: usuarios(quien), pin: "4821") }
    end
  end

  test "el supervisor de otra tienda no autoriza en esta caja" do
    poner_pin!(:supervisor) # supervisor de la Tienda Centro
    sesion_norte = con_tenant(@empresa) { SesionCaja.create!(caja: cajas(:caja_norte), usuario: usuarios(:admin)) }
    error = assert_raises(Ventas::DescuentoRequiereAutorizacion) do
      cobrar!(500, sesion: sesion_norte, autorizador: usuarios(:supervisor), pin: "4821")
    end
    assert_match "no puede autorizar descuentos en esta tienda", error.message
  end

  test "el admin o supervisor que cobra se autoriza solo, sin PIN" do
    factura = cobrar!(1_500, usuario: usuarios(:admin)).factura
    assert_equal usuarios(:admin), sin_tenant { AutorizacionDescuento.find_by!(factura: factura).autorizado_por }
  end

  test "regla apagada: el descuento va hasta el valor de la línea, como antes" do
    sin_tenant { @empresa.update!(descuento_libre_pct: nil) }
    assert_equal 150, cobrar!(2_000).factura.total_centavos
    assert_equal 0, autorizaciones
  end

  test "aislamiento: un admin de otra empresa no autoriza aunque su PIN sea correcto" do
    secundaria = empresas(:secundaria)
    sin_tenant { secundaria.update!(descuento_libre_pct: 0) }
    poner_pin!(:admin) # admin solo de la empresa principal
    error = assert_raises(Ventas::DescuentoRequiereAutorizacion) do
      cobrar!(100, usuario: usuarios(:cajero_segunda), sesion: sesiones_caja(:segunda_abierta), producto: productos(:clavos),
                   autorizador: usuarios(:admin), pin: "4821")
    end
    assert_match "no puede autorizar", error.message
    assert_equal 0, usuarios(:admin).reload.pin_intentos_fallidos, "ni siquiera se probó el PIN"
  end

  test "AutorizacionDescuento queda aislada por empresa" do
    propia = cobrar!(1_500, usuario: usuarios(:admin)).factura
    ajena = Ventas::Cobrar.new(sesion_caja: sesiones_caja(:segunda_abierta), usuario: usuarios(:cajero_segunda))
                          .cobrar!(lineas: [ { producto: productos(:clavos), cantidad_milesimas: 1_000, descuento_centavos: 0 } ],
                                   forma: :efectivo).factura
    con_tenant(empresas(:secundaria)) do
      AutorizacionDescuento.create!(factura: ajena, autorizado_por: usuarios(:cajero_segunda), usuario: usuarios(:cajero_segunda), porcentaje: 0)
    end
    assert propia
    assert_aislado(AutorizacionDescuento, propia: @empresa, ajena: empresas(:secundaria))
    assert_aislado(AutorizacionDescuento, propia: empresas(:secundaria), ajena: @empresa)
    con_tenant(@empresa) do
      cruzada = AutorizacionDescuento.new(factura: ajena, autorizado_por: usuarios(:admin), usuario: usuarios(:admin), porcentaje: 0)
      refute cruzada.valid?, "una factura de otra empresa"
    end
  end
end
