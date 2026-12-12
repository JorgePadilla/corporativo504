require "test_helper"

# "Entrar como soporte" (docs/DECISIONES.md, 12 de diciembre de 2026): el usuario plataforma entra a una empresa como
# admin de todas las tiendas durante 1 hora, con motivo; queda en la bitácora accesos_soporte y lo que hace, a su nombre.
class Plataforma::AccesosSoporteTest < ActionDispatch::IntegrationTest
  setup do
    travel_to Time.zone.local(2026, 12, 12, 9, 0)
    @empresa = empresas(:principal)
    @plataforma = usuarios(:plataforma)
  end

  def sesion_actual = SesionUsuario.order(:id).last

  def entrar(empresa = @empresa, motivo: "Cargar el CAI nuevo")
    post plataforma_empresa_acceso_soporte_path(empresa), params: { acceso_soporte: { motivo: motivo } }
  end

  test "entra con motivo: es admin de la empresa, se ve la franja y queda en la bitácora" do
    iniciar_sesion(@plataforma)
    get new_plataforma_empresa_acceso_soporte_path(@empresa)
    assert_response :success
    assert_select "#form-acceso-soporte textarea[name='acceso_soporte[motivo]']"

    assert_difference -> { AccesoSoporte.count }, 1 do
      entrar(motivo: "  Cargar   el CAI nuevo ")
    end
    assert_redirected_to root_path
    assert_match "como soporte hasta las 10:00 a. m.", flash[:notice]

    acceso = AccesoSoporte.last
    assert_equal [ @plataforma.id, @empresa.id, "Cargar el CAI nuevo", Time.current, nil ],
                 acceso.values_at(:usuario_id, :empresa_id, :motivo, :inicio_at, :fin_at)
    assert acceso.ip_address.present?
    assert_equal @empresa.id, sesion_actual.reload.empresa_id

    follow_redirect!
    assert_response :success
    assert_select "#empresa-activa", @empresa.nombre_visible
    assert_select "#modo-soporte", /hasta las 10:00 a\. m\./

    get admin_membresias_path
    assert_response :success
    assert_select "#modo-soporte"
    assert_respuesta_aislada(empresas(:secundaria).nombre_visible, tiendas(:segunda).nombre)
  end

  test "sin motivo no entra" do
    iniciar_sesion(@plataforma)
    assert_no_difference -> { AccesoSoporte.count } do
      entrar(motivo: "   ")
    end
    assert_response :unprocessable_content
    assert_nil sesion_actual.reload.empresa_id
  end

  test "lo que hace adentro queda a su nombre" do
    iniciar_sesion(@plataforma)
    entrar
    post caja_abrir_path(cajas(:caja2)), params: { apertura: { fondo_inicial: "100" } }

    turno = con_tenant(@empresa) { SesionCaja.where(caja: cajas(:caja2)).order(:id).last }
    assert_equal @plataforma.id, turno.usuario_id
  end

  test "Salir de soporte anota el fin y vuelve a la ficha de la empresa" do
    iniciar_sesion(@plataforma)
    entrar
    travel 20.minutes

    delete plataforma_acceso_soporte_path
    assert_redirected_to plataforma_empresa_path(@empresa)
    assert_equal Time.current, AccesoSoporte.last.fin_at
    assert_nil sesion_actual.reload.empresa_id

    get root_path
    assert_redirected_to plataforma_root_path
  end

  test "a la hora lo saca: el fin queda en la hora en que venció" do
    iniciar_sesion(@plataforma)
    entrar
    travel 61.minutes

    get root_path
    assert_redirected_to plataforma_root_path
    assert_equal "Terminó el acceso de soporte a #{@empresa.nombre_visible}.", flash[:alert]
    assert_equal Time.zone.local(2026, 12, 12, 10, 0), AccesoSoporte.last.fin_at
    assert_nil sesion_actual.reload.empresa_id
  end

  test "cerrar sesión cierra el acceso" do
    iniciar_sesion(@plataforma)
    entrar
    travel 5.minutes

    cerrar_sesion
    assert_equal Time.current, AccesoSoporte.last.fin_at
  end

  test "no entra a una empresa desactivada, y desactivarla lo saca" do
    iniciar_sesion(@plataforma)
    @empresa.update!(activa: false)
    assert_no_difference -> { AccesoSoporte.count } do
      entrar
    end
    assert_redirected_to plataforma_empresa_path(@empresa)

    @empresa.update!(activa: true)
    entrar
    @empresa.update!(activa: false)
    get root_path
    assert_redirected_to plataforma_root_path
    assert AccesoSoporte.last.fin_at.present?
  end

  test "un acceso de otra empresa no abre la empresa activa de la sesión" do
    iniciar_sesion(@plataforma)
    entrar
    sesion_actual.update!(empresa_id: empresas(:secundaria).id)

    get root_path
    assert_redirected_to plataforma_root_path
    assert_nil sesion_actual.reload.empresa_id
  end

  test "los roles de una empresa no pueden entrar ni salir de soporte" do
    %i[admin cajero].each do |nombre|
      iniciar_sesion(usuarios(nombre))
      get new_plataforma_empresa_acceso_soporte_path(@empresa)
      assert_response :forbidden
      assert_no_difference -> { AccesoSoporte.count } do
        entrar(empresas(:secundaria))
      end
      assert_response :forbidden
      delete plataforma_acceso_soporte_path
      assert_response :forbidden
      cerrar_sesion
    end
  end

  test "la ficha de la empresa muestra el botón y la bitácora" do
    iniciar_sesion(@plataforma)
    entrar(motivo: "Revisar el cierre de ayer")
    delete plataforma_acceso_soporte_path

    get plataforma_empresa_path(@empresa)
    assert_select "#entrar-como-soporte[href=?]", new_plataforma_empresa_acceso_soporte_path(@empresa)
    assert_select "#accesos-soporte", /Revisar el cierre de ayer/
    assert_select "#accesos-soporte", /#{@plataforma.nombre}/
  end
end
