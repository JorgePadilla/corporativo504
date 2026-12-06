require "test_helper"

# Permisos del frente caja (docs/DECISIONES.md): cajero solo SU turno, supervisor cualquier caja de su tienda,
# bodeguero nada; aprobar diferencias solo supervisor y admin. Y aislamiento entre empresas.
class CajaAccesoTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @abierta = sesiones_caja(:abierta) # caja1, de la cajera
  end

  def turno_del_supervisor_en_caja2
    con_tenant(@empresa) { SesionCaja.abrir!(caja: cajas(:caja2), usuario: usuarios(:supervisor), fondo_inicial_centavos: 0) }
  end

  def cierre_con_faltante
    con_tenant(@empresa) do
      @abierta.cerrar!(efectivo_contado_centavos: 49_000)
      @abierta
    end
  end

  test "el bodeguero no entra a nada de caja" do
    iniciar_sesion(usuarios(:bodeguero))

    get caja_root_path
    assert_response :forbidden
    get caja_abrir_path(cajas(:caja2))
    assert_response :forbidden
    post caja_abrir_path(cajas(:caja2)), params: { apertura: { fondo_inicial: "100" } }
    assert_response :forbidden
    get caja_sesion_path(@abierta)
    assert_response :forbidden
    get caja_cierre_path(@abierta)
    assert_response :forbidden
    post caja_cierre_path(@abierta), params: conteo_params({ 50_000 => 1 })
    assert_response :forbidden
    get caja_imprimir_cierre_path(@abierta)
    assert_response :forbidden
    post caja_movimientos_path(@abierta), params: { movimiento: { tipo: "salida", monto: "5", motivo: "x" } }
    assert_response :forbidden

    assert_nil con_tenant(@empresa) { cajas(:caja2).sesion_abierta }
    assert @abierta.reload.abierta?
    assert_empty con_tenant(@empresa) { MovimientoCaja.all.to_a }
  end

  test "la cajera no opera el turno de otro usuario" do
    ajena = turno_del_supervisor_en_caja2
    iniciar_sesion(usuarios(:cajero))

    get caja_sesion_path(ajena)
    assert_response :forbidden
    get caja_cierre_path(ajena)
    assert_response :forbidden
    post caja_cierre_path(ajena), params: conteo_params({ 100 => 1 })
    assert_response :forbidden
    post caja_movimientos_path(ajena), params: { movimiento: { tipo: "salida", monto: "5", motivo: "x" } }
    assert_response :forbidden
    assert ajena.reload.abierta?

    get caja_root_path
    assert_response :success
    assert_select "#caja_#{cajas(:caja2).id} a", text: "Cerrar caja", count: 0
    assert_select "#caja_#{cajas(:caja1).id} a", text: "Cerrar caja"
  end

  test "la cajera no aprueba diferencias" do
    sesion = cierre_con_faltante
    iniciar_sesion(usuarios(:cajero))

    patch caja_aprobar_cierre_path(sesion)
    assert_response :forbidden
    assert sesion.reload.aprobacion_pendiente?
  end

  test "el bodeguero no aprueba diferencias" do
    sesion = cierre_con_faltante
    iniciar_sesion(usuarios(:bodeguero))

    patch caja_aprobar_cierre_path(sesion)
    assert_response :forbidden
    assert sesion.reload.aprobacion_pendiente?
  end

  test "el supervisor opera cualquier caja de su tienda, pero no las de otra tienda" do
    iniciar_sesion(usuarios(:supervisor))

    get caja_cierre_path(@abierta) # turno de la cajera, misma tienda
    assert_response :success
    post caja_movimientos_path(@abierta), params: { movimiento: { tipo: "entrada", monto: "20", motivo: "Cambio" } }
    assert_redirected_to caja_sesion_path(@abierta)

    get caja_abrir_path(cajas(:caja_norte)) # Tienda Norte
    assert_response :forbidden
    post caja_abrir_path(cajas(:caja_norte)), params: { apertura: { fondo_inicial: "100" } }
    assert_response :forbidden
    assert_nil con_tenant(@empresa) { cajas(:caja_norte).sesion_abierta }

    get caja_root_path
    assert_select "#caja_#{cajas(:caja_norte).id}", count: 0
  end

  test "el admin abre cajas de cualquier tienda" do
    iniciar_sesion(usuarios(:admin))

    get caja_abrir_path(cajas(:caja_norte))
    assert_response :success
    post caja_abrir_path(cajas(:caja_norte)), params: { apertura: { fondo_inicial: "300.00" } }
    sesion = turno_abierto(cajas(:caja_norte))
    assert_redirected_to destino_al_abrir(sesion)
    assert_equal 30_000, sesion.fondo_inicial_centavos
  end

  test "una sola sesión abierta por caja" do
    iniciar_sesion(usuarios(:supervisor))

    get caja_abrir_path(cajas(:caja1)) # ya abierta por la cajera: no muestra el formulario
    assert_redirected_to destino_al_abrir(@abierta)
    post caja_abrir_path(cajas(:caja1)), params: { apertura: { fondo_inicial: "100" } }
    assert_redirected_to destino_al_abrir(@abierta)
    assert_equal 1, con_tenant(@empresa) { SesionCaja.abierta.where(caja: cajas(:caja1)).count }
  end

  test "un fondo inválido no abre la caja" do
    iniciar_sesion(usuarios(:cajero))

    post caja_abrir_path(cajas(:caja2)), params: { apertura: { fondo_inicial: "1,5" } }
    assert_response :unprocessable_entity
    assert_select "#error-apertura", /no es válido/
    post caja_abrir_path(cajas(:caja2)), params: { apertura: { fondo_inicial: "" } }
    assert_response :unprocessable_entity
    assert_nil con_tenant(@empresa) { cajas(:caja2).sesion_abierta }
  end

  test "un conteo inválido no cierra la caja" do
    iniciar_sesion(usuarios(:cajero))

    post caja_cierre_path(@abierta), params: conteo_params({ 50_000 => "-1", 100 => "2.5" })
    assert_response :unprocessable_entity
    assert_select "#error-cierre", /L 500/
    assert @abierta.reload.abierta?
  end

  test "aislamiento: los modelos de caja no ven otra empresa" do
    con_tenant(empresas(:secundaria)) do
      MovimientoCaja.registrar!(sesion_caja: sesiones_caja(:segunda_abierta), tipo: :salida, monto_centavos: 1_000,
                                motivo: "Gasto de la segunda", usuario: usuarios(:cajero_segunda))
    end
    con_tenant(@empresa) do
      MovimientoCaja.registrar!(sesion_caja: @abierta, tipo: :entrada, monto_centavos: 500, motivo: "Cambio",
                                usuario: usuarios(:cajero))
    end

    assert_aislado(SesionCaja, propia: @empresa, ajena: empresas(:secundaria))
    assert_aislado(MovimientoCaja, propia: @empresa, ajena: empresas(:secundaria))
  end

  test "aislamiento: las pantallas de caja no muestran otra empresa" do
    con_tenant(empresas(:secundaria)) do
      sesiones_caja(:segunda_abierta).cerrar!(efectivo_contado_centavos: 1)
    end

    iniciar_sesion(usuarios(:admin))
    get caja_root_path
    assert_respuesta_aislada(cajas(:caja_segunda).nombre, usuarios(:cajero_segunda).nombre)

    get caja_sesion_path(@abierta)
    assert_respuesta_aislada(cajas(:caja_segunda).nombre, usuarios(:cajero_segunda).nombre)

    # Ids de otra empresa: no existen para esta
    get caja_sesion_path(sesiones_caja(:segunda_abierta))
    assert_response :not_found
    get caja_cierre_path(sesiones_caja(:segunda_abierta))
    assert_response :not_found
    get caja_abrir_path(cajas(:caja_segunda))
    assert_response :not_found
    patch caja_aprobar_cierre_path(sesiones_caja(:segunda_abierta))
    assert_response :not_found
  end

  test "el dueño solo ve las cajas de la empresa activa" do
    iniciar_sesion(usuarios(:dueno), empresa: empresas(:secundaria)) # cajero en la segunda
    get caja_root_path
    assert_response :success
    assert_select "#caja_#{cajas(:caja_segunda).id}"
    assert_respuesta_aislada(cajas(:caja1).nombre, cajas(:caja_norte).nombre, usuarios(:cajero).nombre)
  end
end
