require "test_helper"

# «Ajustar numeración» (Admin::AjusteNumeracion): cuando ningún CAI vigente cubre el siguiente número de la caja y el
# primer CAI vigente empieza después (1..300 agotado y llegó 401..1400), la caja queda bloqueada y el aviso manda al
# admin a esta acción, que pasa la serie a rango_inicial - 1. Solo hacia adelante, sin documentos en el hueco; los
# números saltados de un CAI vencido o dado de baja siguen en el aviso del Art. 42.
class Admin::AjustarNumeracionTest < ActionDispatch::IntegrationTest
  CAI = "9C072C-8BAF47-5C3D9E-6A1B8C-7D4E0F-3A".freeze

  setup do
    @empresa = empresas(:principal)
    @caja = cajas(:caja2) # 1..300, vence en 12 días
    @sesion = con_tenant(@empresa) { SesionCaja.create!(caja: @caja, usuario: usuarios(:supervisor)) }
    iniciar_sesion(usuarios(:admin))
  end

  def usar_hasta!(n, caja: @caja, sesion: @sesion, identificador: "000-002-01")
    crear_documento!(sesion: sesion, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ],
                     numero: format("%s-%08d", identificador, n), creada_at: 1.day.ago)
    con_tenant(@empresa) { SerieDocumento.create!(caja: caja, tipo_documento: :factura, ultimo_numero: n) }
  end

  def registrar!(inicio, fin, caja: @caja, cai: CAI)
    con_tenant(@empresa) do
      rango = CaiRango.new(empresa: @empresa, caja: caja, cai: cai, tipo_documento: "factura", rango_inicial: inicio,
                           rango_final: fin, fecha_limite: Date.current + 300)
      assert rango.registrar_con_serie, rango.errors.full_messages.to_sentence
      rango
    end
  end

  def ultimo(caja = @caja) = con_tenant(@empresa) { SerieDocumento.ultimo_numero(caja, :factura) }

  def emitir!(sesion = @sesion)
    Facturacion::Emision.new(sesion_caja: sesion, usuario: usuarios(:supervisor))
                        .emitir!(lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ])
  end

  def no_usados(caja = @caja)
    con_tenant(@empresa) do
      Reportes::Sar::DocumentosNoUsados.new(tiendas: Tienda.all).filas.select { |f| f.caja == caja }.map(&:rango_sin_usar)
    end
  end

  test "1..300 agotado y 401..1400 nuevo: el aviso manda a ajustar, el admin ajusta y la caja factura desde el 401" do
    usar_hasta!(300)
    nuevo = registrar!(401, 1_400)

    salud = Facturacion::SaludCai.new(caja: @caja)
    assert_equal :fuera_de_rango, salud.estado
    error = assert_raises(Facturacion::Error) { emitir! }
    assert_equal salud.mensaje, error.message
    assert_match "(301) está antes del rango de su CAI vigente (401 a 1400)", error.message
    assert_match "Administración › Rangos CAI («Ajustar numeración»", error.message

    get admin_cai_rangos_path
    assert_select "form[action=?] button", ajustar_numeracion_admin_cai_rango_path(nuevo), text: "Ajustar numeración"
    assert_select "form[action=?]", ajustar_numeracion_admin_cai_rango_path(cai_rangos(:caja2_factura)), count: 0
    assert_select "form[action=?]", ajustar_numeracion_admin_cai_rango_path(cai_rangos(:caja1_factura)), count: 0

    patch ajustar_numeracion_admin_cai_rango_path(nuevo)
    assert_redirected_to admin_cai_rangos_path
    assert_equal "Numeración de Caja 2 (000-002-01) ajustada: el siguiente número pasa del 301 al 401 (CAI #{CAI}). " \
                 "Los números 301 a 400 no se emitirán; los que eran de un CAI vencido o dado de baja salen en el aviso " \
                 "de documentos no usados (Art. 42).", flash[:notice]
    assert_equal 400, ultimo
    assert Facturacion::SaludCai.new(caja: @caja).emite?
    assert_equal "000-002-01-00000401", emitir!.numero

    # Repetir la petición no mueve nada.
    patch ajustar_numeracion_admin_cai_rango_path(nuevo)
    assert_redirected_to admin_cai_rangos_path
    assert_match "ya llega a este rango: el siguiente número es el 402", flash[:alert]
    assert_equal 401, ultimo

    # 301..400 no eran de ningún CAI: no se avisan. El 1..300 se usó completo.
    travel_to(Date.current + 13) { assert_empty no_usados }
  end

  test "los números saltados que eran de un CAI dado de baja siguen en el aviso del Art. 42" do
    usar_hasta!(300)
    muerto = registrar!(351, 380, cai: "9C072C-8BAF47-5C3D9E-6A1B8C-7D4E0F-3B")
    con_tenant(@empresa) { muerto.update!(activo: false) }
    nuevo = registrar!(401, 1_400)

    patch ajustar_numeracion_admin_cai_rango_path(nuevo)
    assert_redirected_to admin_cai_rangos_path
    assert_equal 400, ultimo
    assert_equal "000-002-01-00000401", emitir!.numero
    assert_equal [ "000-002-01-00000351 al 000-002-01-00000380" ], no_usados
  end

  test "un CAI vigente que se traslapa con el vencido: tras ajustar, el Art. 42 avisa lo que quedó sin usar del vencido" do
    caja = cajas(:caja_norte) # 1..1000 vencido ayer
    sesion = con_tenant(@empresa) { SesionCaja.create!(caja: caja, usuario: usuarios(:supervisor)) }
    usar_hasta!(800, caja: caja, sesion: sesion, identificador: "001-001-01")
    nuevo = con_tenant(@empresa) do # se traslapa con el vencido: el alta de la administración no lo deja, los datos sí
      CaiRango.create!(caja: caja, cai: CAI, tipo_documento: "01", rango_inicial: 900, rango_final: 1_900,
                       fecha_limite: Date.current + 300)
    end
    assert_equal :fuera_de_rango, Facturacion::SaludCai.new(caja: caja).estado

    patch ajustar_numeracion_admin_cai_rango_path(nuevo)
    assert_equal 899, ultimo(caja)
    assert_equal "001-001-01-00000900", emitir!(sesion).numero
    assert_equal [ "001-001-01-00000801 al 001-001-01-00001000" ], no_usados(caja)
  end

  test "no ajusta si un CAI vigente cubre el siguiente número, si no es el primer CAI que sigue o si hay documentos en el hueco" do
    usar_hasta!(250) # 251 lo cubre el 1..300 vigente
    primero = registrar!(401, 500)
    segundo = registrar!(601, 700, cai: "9C072C-8BAF47-5C3D9E-6A1B8C-7D4E0F-3B")

    patch ajustar_numeracion_admin_cai_rango_path(primero)
    assert_match "el siguiente número (251) lo cubre un CAI vigente", flash[:alert]
    assert_equal 250, ultimo

    con_tenant(@empresa) { SerieDocumento.where(caja: @caja).update_all(ultimo_numero: 300) }
    patch ajustar_numeracion_admin_cai_rango_path(segundo) # saltaría el 401..500 vigente
    assert_match "hay otro CAI vigente antes", flash[:alert]
    assert_equal 300, ultimo

    crear_documento!(sesion: @sesion, lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1_000 } ],
                     numero: "000-002-01-00000350")
    get admin_cai_rangos_path
    assert_select "form[action=?]", ajustar_numeracion_admin_cai_rango_path(primero) # la lista no consulta facturas
    patch ajustar_numeracion_admin_cai_rango_path(primero)
    assert_equal "No se puede ajustar la numeración de Caja 2 (000-002-01): ya hay documentos entre el 301 y el 400.",
                 flash[:alert]
    assert_equal 300, ultimo
  end

  test "solo el admin de la empresa: supervisor 403 y otra empresa 404" do
    usar_hasta!(300)
    nuevo = registrar!(401, 1_400)

    cerrar_sesion
    iniciar_sesion(usuarios(:supervisor))
    patch ajustar_numeracion_admin_cai_rango_path(nuevo)
    assert_response :forbidden
    assert_equal 300, ultimo

    cerrar_sesion
    membresias(:cajero_segunda).update!(rol: "admin")
    iniciar_sesion(usuarios(:cajero_segunda))
    patch ajustar_numeracion_admin_cai_rango_path(nuevo)
    assert_response :not_found
    assert_equal 300, ultimo
  end
end
