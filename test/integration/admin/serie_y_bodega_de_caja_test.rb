require "test_helper"

# El primer CAI de una caja y tipo fija el arranque de la serie (rango_inicial - 1), y una caja solo usa bodegas activas.
class Admin::SerieYBodegaDeCajaTest < ActionDispatch::IntegrationTest
  CAI = "8BF61B-7A9E36-4B2C8D-5F0A7B-6C3D9E-2F".freeze

  setup do
    @empresa = empresas(:principal)
    iniciar_sesion(usuarios(:admin))
  end

  def caja_nueva!(punto = "002")
    con_tenant(@empresa) { Caja.create!(tienda: tiendas(:norte), bodega: bodegas(:norte), nombre: "Caja Norte #{punto}", punto_emision: punto) }
  end

  def registrar_cai(caja, desde, hasta, tipo: "factura")
    post admin_cai_rangos_path, params: { cai_rango: { caja_id: caja.id, cai: CAI, tipo_documento: tipo, rango_inicial: desde,
                                                       rango_final: hasta, fecha_limite: Date.current + 180 } }
  end

  def ultimo(caja, tipo = :factura) = con_tenant(@empresa) { SerieDocumento.ultimo_numero(caja, tipo) }

  test "primer CAI 501..1000: la serie queda en 500 y la primera factura es la 501" do
    caja = caja_nueva!
    registrar_cai(caja, 501, 1_000)
    assert_redirected_to admin_cai_rangos_path
    assert_equal 500, ultimo(caja)

    con_tenant(@empresa) do
      rango = CaiRango.find_by!(caja: caja, tipo_documento: "factura")
      assert_equal 500, rango.disponibles(ultimo(caja))
      assert_equal :vigente, rango.estado_administracion
    end

    sesion = con_tenant(@empresa) { SesionCaja.create!(caja: caja, usuario: usuarios(:admin)) }
    factura = Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:admin))
                                  .emitir!(tipo: :factura, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
    assert_equal "001-002-01-00000501", factura.numero
    assert_equal 501, ultimo(caja)
  end

  test "un CAI desde 1 deja la serie en 0; el segundo CAI o una serie que ya emitió no se mueven" do
    desde_uno = caja_nueva!("003")
    registrar_cai(desde_uno, 1, 500)
    assert_equal 0, ultimo(desde_uno)

    caja = caja_nueva!("004")
    registrar_cai(caja, 101, 200)
    assert_equal 100, ultimo(caja)
    registrar_cai(caja, 1_001, 2_000) # segundo rango de la misma caja y tipo: la serie sigue donde iba
    assert_redirected_to admin_cai_rangos_path
    assert_equal 100, ultimo(caja)

    # Nota de crédito de la misma caja: es otra serie y su primer CAI sí la fija.
    registrar_cai(caja, 51, 100, tipo: "nota_credito")
    assert_equal 50, ultimo(caja, :nota_credito)
    assert_equal 100, ultimo(caja)
  end

  test "sin documentos, el primer CAI alinea la serie aunque tenga otro valor; con documentos ya no se mueve" do
    caja = caja_nueva!("005")
    con_tenant(@empresa) { SerieDocumento.create!(caja: caja, tipo_documento: "factura", ultimo_numero: 7) }
    registrar_cai(caja, 501, 1_000)
    assert_redirected_to admin_cai_rangos_path
    assert_equal 500, ultimo(caja), "sin ningún documento de la caja, la serie no ha emitido nada que conservar"

    # Con un documento emitido la serie ya no se mueve, ni aunque se vuelva a guardar el rango.
    sesion = con_tenant(@empresa) { SesionCaja.create!(caja: caja, usuario: usuarios(:admin)) }
    crear_documento!(sesion: sesion, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ],
                     numero: "001-005-01-00000501")
    con_tenant(@empresa) do
      SerieDocumento.where(caja: caja, tipo_documento: "factura").update_all(ultimo_numero: 501)
      rango = CaiRango.find_by!(caja: caja, tipo_documento: "factura")
      rango.assign_attributes(rango_final: 2_000)
      assert rango.registrar_con_serie, rango.errors.full_messages.to_sentence
    end
    assert_equal 501, ultimo(caja)
  end

  test "al crear o editar una caja solo se ofrecen y aceptan bodegas activas" do
    inactiva = con_tenant(@empresa) { Bodega.create!(tienda: tiendas(:norte), nombre: "Bodega Vieja", activa: false) }

    get new_admin_caja_path
    assert_response :success
    assert_select "select[name='caja[bodega_id]'] option", text: "Bodega Vieja", count: 0
    assert_select "select[name='caja[bodega_id]'] option", text: bodegas(:norte).nombre

    assert_no_difference -> { con_tenant(@empresa) { Caja.count } } do
      post admin_cajas_path, params: { caja: { tienda_id: tiendas(:norte).id, bodega_id: inactiva.id, nombre: "Con vieja", punto_emision: "006" } }
    end
    assert_response :unprocessable_content

    # Una caja cuya bodega se desactivó: el formulario pide escoger otra y no guarda con la inactiva.
    caja = caja_nueva!("007")
    con_tenant(@empresa) { caja.update_columns(bodega_id: inactiva.id) }
    get edit_admin_caja_path(caja)
    assert_select "select[name='caja[bodega_id]'] option[value='']", text: "Escoja una bodega activa"
    assert_select "select[name='caja[bodega_id]'] option", text: "Bodega Vieja", count: 0

    patch admin_caja_path(caja), params: { caja: { nombre: "Solo el nombre" } }
    assert_response :unprocessable_content
    assert_select "#errores", /Bodega está inactiva/
    assert_equal "Caja Norte 007", sin_tenant { caja.reload.nombre }

    patch admin_caja_path(caja), params: { caja: { bodega_id: bodegas(:norte).id } }
    assert_redirected_to admin_cajas_path
    assert_equal bodegas(:norte).id, sin_tenant { caja.reload.bodega_id }
  end
end
