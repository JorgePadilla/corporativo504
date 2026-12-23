require "test_helper"

# Consola plataforma: activar, pausar y reanudar la contabilidad de una empresa (docs/DECISIONES.md, 23 de diciembre de
# 2026). Solo usuarios plataforma; cada cambio queda en la bitácora.
class Plataforma::ContabilidadTest < ActionDispatch::IntegrationTest
  setup { @empresa = empresas(:principal) }

  test "activa desde un mes pasado, queda en la bitácora y el resumen lo muestra" do
    iniciar_sesion(usuarios(:plataforma))
    get plataforma_empresa_contabilidad_path(@empresa)
    assert_response :success
    assert_select "#form-activar-contabilidad"

    mes = Reportes::Periodo.hoy.beginning_of_month.prev_month
    post plataforma_empresa_contabilidad_path(@empresa), params: { contabilidad: { desde: mes.strftime("%Y-%m") } }

    assert_redirected_to plataforma_empresa_contabilidad_path(@empresa)
    assert_equal mes, @empresa.reload.contabilidad_desde
    assert @empresa.contabilidad_activa?
    registro = @empresa.bitacora_plataforma.sole
    assert_equal [ "contabilidad_activada", usuarios(:plataforma), mes.iso8601 ],
                 [ registro.accion, registro.usuario, registro.detalle["desde"] ]

    get plataforma_empresa_path(@empresa)
    assert_select "#resumen-contabilidad", text: /Activa/
    get plataforma_empresa_contabilidad_path(@empresa)
    assert_select "#bitacora-contabilidad tbody tr", 1
  end

  test "no acepta un mes futuro ni un texto que no es mes" do
    iniciar_sesion(usuarios(:plataforma))
    [ Reportes::Periodo.hoy.next_month.strftime("%Y-%m"), "diciembre", "" ].each do |valor|
      post plataforma_empresa_contabilidad_path(@empresa), params: { contabilidad: { desde: valor } }
      assert_response :unprocessable_content, valor
    end
    assert_nil @empresa.reload.contabilidad_desde
    assert_empty @empresa.bitacora_plataforma
  end

  test "la fecha de inicio no cambia una vez puesta" do
    activar_contabilidad!(@empresa, desde: Date.new(2026, 11, 1))
    iniciar_sesion(usuarios(:plataforma))

    post plataforma_empresa_contabilidad_path(@empresa), params: { contabilidad: { desde: "2026-10" } }
    assert_redirected_to plataforma_empresa_contabilidad_path(@empresa)
    assert_equal Date.new(2026, 11, 1), @empresa.reload.contabilidad_desde
  end

  test "pausar y reanudar, cada uno en la bitácora; repetir no cambia nada" do
    activar_contabilidad!(@empresa)
    iniciar_sesion(usuarios(:plataforma))

    patch pausar_plataforma_empresa_contabilidad_path(@empresa)
    assert @empresa.reload.contabilidad_pausada?
    patch pausar_plataforma_empresa_contabilidad_path(@empresa)
    patch reanudar_plataforma_empresa_contabilidad_path(@empresa)
    assert @empresa.reload.contabilidad_activa?
    assert_equal %w[contabilidad_pausada contabilidad_reanudada], @empresa.bitacora_plataforma.order(:id).pluck(:accion)
  end

  test "el admin de la empresa no puede activar su propia contabilidad" do
    iniciar_sesion(usuarios(:admin))
    get plataforma_empresa_contabilidad_path(@empresa)
    assert_response :forbidden
    post plataforma_empresa_contabilidad_path(@empresa), params: { contabilidad: { desde: "2026-12" } }
    assert_response :forbidden
    patch pausar_plataforma_empresa_contabilidad_path(@empresa)
    assert_response :forbidden
    assert_nil @empresa.reload.contabilidad_desde
  end

  test "la fecha de inicio es siempre el primer día de un mes" do
    @empresa.contabilidad_desde = Date.new(2026, 12, 15)
    refute @empresa.valid?
    assert_raises(ActiveRecord::StatementInvalid) { @empresa.update_column(:contabilidad_desde, Date.new(2026, 12, 15)) }
  end

  test "la bitácora solo agrega filas y solo de usuarios plataforma" do
    registro = BitacoraPlataforma.registrar!(usuario: usuarios(:plataforma), empresa: @empresa, accion: "contabilidad_pausada")
    assert_raises(ActiveRecord::ReadOnlyRecord) { registro.update!(accion: "contabilidad_reanudada") }
    assert_raises(ActiveRecord::RecordInvalid) do
      BitacoraPlataforma.registrar!(usuario: usuarios(:admin), empresa: @empresa, accion: "contabilidad_pausada")
    end
  end
end
