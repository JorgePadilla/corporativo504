require "test_helper"

# Rangos CAI: alta (CAI, tipo 01/06, rango, fecha límite) y vista de disponibles y por vencer.
class Admin::CaiRangosTest < ActionDispatch::IntegrationTest
  setup { iniciar_sesion(usuarios(:admin)) }

  def rango_nuevo(**cambios)
    { caja_id: cajas(:caja2).id, cai: "8BF61B-7A9E36-4B2C8D-5F0A7B-6C3D9E-2F", tipo_documento: "nota_credito",
      rango_inicial: 1, rango_final: 250, fecha_limite: Date.current + 180 }.merge(cambios)
  end

  test "muestra disponibles, por vencer y vencidos, solo de la empresa activa" do
    sin_tenant { series_documento(:caja1_factura).update!(ultimo_numero: 1200) }
    get admin_cai_rangos_path

    assert_response :success
    assert_select "#rangos-cai tr", text: /Caja 1.*Factura \(01\).*3,800.*Vigente/m
    assert_select "#rangos-cai tr", text: /Caja 2.*Por vencer/m
    assert_select "#rangos-cai tr", text: /Caja Norte.*Vencido/m
    assert_respuesta_aislada(cai_rangos(:caja_segunda_factura).cai, cajas(:caja_segunda).nombre)
  end

  test "registra un rango de notas de crédito y crea su serie" do
    assert_difference -> { con_tenant(empresas(:principal)) { CaiRango.count } } => 1,
                      -> { con_tenant(empresas(:principal)) { SerieDocumento.count } } => 1 do
      post admin_cai_rangos_path, params: { cai_rango: rango_nuevo }
    end
    assert_redirected_to admin_cai_rangos_path

    con_tenant(empresas(:principal)) do
      rango = CaiRango.order(:id).last
      assert_equal [ cajas(:caja2).id, "nota_credito", 1, 250, true ],
                   rango.values_at(:caja_id, :tipo_documento, :rango_inicial, :rango_final, :activo)
      assert_equal "000-002-06-00000001 al 000-002-06-00000250", rango.autorizacion_invoicehn.range_label
      assert SerieDocumento.exists?(caja: cajas(:caja2), tipo_documento: "nota_credito", ultimo_numero: 0)
    end
  end

  test "no duplica la serie si ya existe (un rango nuevo para la misma caja y tipo)" do
    assert_no_difference -> { con_tenant(empresas(:principal)) { SerieDocumento.count } } do
      post admin_cai_rangos_path, params: { cai_rango: rango_nuevo(caja_id: cajas(:caja1).id, tipo_documento: "factura",
                                                                     rango_inicial: 5001, rango_final: 9000) }
    end
    assert_redirected_to admin_cai_rangos_path
  end

  test "rechaza rangos traslapados, invertidos, vencidos, sin CAI o de tipo 07" do
    casos = {
      "traslapa" => rango_nuevo(caja_id: cajas(:caja1).id, tipo_documento: "factura", rango_inicial: 4000, rango_final: 6000),
      "invertido" => rango_nuevo(rango_inicial: 500, rango_final: 100),
      "vencido" => rango_nuevo(fecha_limite: Date.current - 1),
      "sin CAI" => rango_nuevo(cai: "  "),
      "nota de débito" => rango_nuevo(tipo_documento: "nota_debito"),
      "fuera del máximo del SAR" => rango_nuevo(rango_final: 100_000_000)
    }
    casos.each do |caso, datos|
      assert_no_difference -> { con_tenant(empresas(:principal)) { CaiRango.count } }, caso do
        post admin_cai_rangos_path, params: { cai_rango: datos }
      end
      assert_response :unprocessable_content, caso
      assert_select "#errores", { minimum: 1 }, caso
    end
  end

  test "no registra un rango en una caja de otra empresa" do
    assert_no_difference -> { sin_tenant { CaiRango.count } } do
      post admin_cai_rangos_path, params: { cai_rango: rango_nuevo(caja_id: cajas(:caja_segunda).id) }
    end
    assert_response :not_found
  end

  test "un rango de otra empresa no se ve ni se cambia (404)" do
    ajeno = cai_rangos(:caja_segunda_factura)

    get edit_admin_cai_rango_path(ajeno)
    assert_response :not_found
    patch admin_cai_rango_path(ajeno), params: { cai_rango: { rango_final: 10 } }
    assert_response :not_found
    patch estado_admin_cai_rango_path(ajeno)
    assert_response :not_found
    assert_equal [ 2000, true ], sin_tenant { ajeno.reload.values_at(:rango_final, :activo) }
  end

  test "da de baja y reactiva un rango" do
    patch estado_admin_cai_rango_path(cai_rangos(:caja2_factura)), params: { activo: "0" }
    assert_redirected_to admin_cai_rangos_path
    refute sin_tenant { cai_rangos(:caja2_factura).reload.activo }

    get admin_cai_rangos_path
    assert_select "#rangos-cai tr", text: /Caja 2.*Dado de baja/m

    patch estado_admin_cai_rango_path(cai_rangos(:caja2_factura)), params: { activo: "1" }
    assert sin_tenant { cai_rangos(:caja2_factura).reload.activo }
  end

  test "se corrige mientras no tiene documentos; con facturas emitidas ya no" do
    patch admin_cai_rango_path(cai_rangos(:caja2_factura)), params: { cai_rango: { rango_final: 450 } }
    assert_redirected_to admin_cai_rangos_path
    assert_equal 450, sin_tenant { cai_rangos(:caja2_factura).reload.rango_final }

    con_tenant(empresas(:principal)) { crear_documento!(sesion: sesiones_caja(:abierta), lineas: [ { producto: productos(:arroz), cantidad_milesimas: 1000 } ]) }
    patch admin_cai_rango_path(cai_rangos(:caja1_factura)), params: { cai_rango: { rango_final: 10 } }
    assert_response :forbidden
    assert_equal 5000, sin_tenant { cai_rangos(:caja1_factura).reload.rango_final }
  end
end
