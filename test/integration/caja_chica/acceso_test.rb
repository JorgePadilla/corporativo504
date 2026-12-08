require "test_helper"

# Permisos de caja chica (docs/DECISIONES.md, "Llantera, cliente 2"): usar_caja_chica (admin, supervisor) y
# administrar_caja_chica (admin). Cajero y bodeguero, nada. El supervisor limitado a su tienda no ve la caja chica de
# otra. Y aislamiento entre empresas: caja chica, tienda o turno de otra empresa no se encuentran.
class CajaChicaAccesoTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @centro = caja_chica!(tiendas(:centro), fondo: 100_000)
    @gasto = movimiento_chica!(@centro, :gasto, 1_000, descripcion: "Café de la reunión")
    con_tenant(@empresa) do
      @gasto.comprobante.attach(io: File.open(Rails.root.join("test/fixtures/files/compras/factura.png")),
                                filename: "factura.png", content_type: "image/png")
    end
  end

  def gasto_params(monto: "5") = { operacion: { tipo: "gasto", monto: monto, categoria: "otro", descripcion: "x" } }
  def ajuste_params = { operacion: { tipo: "ajuste", signo: "resta", monto: "5", descripcion: "x" } }
  def reposicion_params = { operacion: { tipo: "reposicion", origen: "externo", monto: "5" } }

  # Todas las rutas de caja chica sobre una caja: [verbo, ruta, params].
  def rutas_de(caja, movimiento)
    [
      [ :get, caja_chica_path(caja) ], [ :get, edit_caja_chica_path(caja) ],
      [ :patch, caja_chica_path(caja), { caja_chica: { fondo: "1,000", activa: "1" } } ],
      [ :get, nuevo_movimiento_caja_chica_path(caja, tipo: "gasto") ],
      [ :get, nuevo_movimiento_caja_chica_path(caja, tipo: "reposicion") ],
      [ :get, nuevo_movimiento_caja_chica_path(caja, tipo: "ajuste") ],
      [ :post, movimientos_caja_chica_path(caja), gasto_params ],
      [ :post, movimientos_caja_chica_path(caja), reposicion_params ],
      [ :post, movimientos_caja_chica_path(caja), ajuste_params ],
      [ :get, comprobante_caja_chica_path(caja, movimiento_id: movimiento.id) ],
      [ :get, caja_chica_path(caja, format: :xlsx) ]
    ]
  end

  def pedir(verbo, ruta, params = nil) = public_send(verbo, ruta, params: params)

  test "cajero y bodeguero no entran a nada de caja chica ni ven el enlace" do
    %i[cajero bodeguero].each do |rol|
      iniciar_sesion(usuarios(rol))
      get root_path
      assert_select "a[href='#{cajas_chicas_path}']", count: 0

      [ [ :get, cajas_chicas_path ], [ :get, new_caja_chica_path ],
        [ :post, cajas_chicas_path, { caja_chica: { tienda_id: tiendas(:norte).id, fondo: "100" } } ],
        *rutas_de(@centro, @gasto) ].each do |verbo, ruta, params|
        pedir(verbo, ruta, params)
        assert_response :forbidden, "#{rol}: #{verbo} #{ruta}"
      end
      cerrar_sesion
    end

    con_tenant(@empresa) do
      assert_equal 1, CajaChica.count
      assert_equal 1, MovimientoCajaChica.count
      assert_equal 100_000, @centro.reload.fondo_centavos
    end
  end

  test "el supervisor usa la caja chica de su tienda pero no la administra ni ajusta" do
    iniciar_sesion(usuarios(:supervisor))
    get root_path
    assert_select "a[href='#{cajas_chicas_path}']", "Caja chica"

    get cajas_chicas_path
    assert_response :success
    assert_select "a[href='#{new_caja_chica_path}']", count: 0
    get caja_chica_path(@centro)
    assert_response :success
    assert_select "#accion-gasto"
    assert_select "#accion-reposicion"
    assert_select "#accion-ajuste", count: 0
    assert_select "#accion-editar", count: 0
    get comprobante_caja_chica_path(@centro, movimiento_id: @gasto.id)
    assert_response :success

    post movimientos_caja_chica_path(@centro), params: gasto_params
    assert_redirected_to caja_chica_path(@centro)
    post movimientos_caja_chica_path(@centro), params: reposicion_params
    assert_redirected_to caja_chica_path(@centro)

    [ [ :get, new_caja_chica_path ], [ :post, cajas_chicas_path, { caja_chica: { tienda_id: tiendas(:norte).id, fondo: "100" } } ],
      [ :get, edit_caja_chica_path(@centro) ], [ :patch, caja_chica_path(@centro), { caja_chica: { fondo: "1", activa: "1" } } ],
      [ :get, nuevo_movimiento_caja_chica_path(@centro, tipo: "ajuste") ],
      [ :post, movimientos_caja_chica_path(@centro), ajuste_params ] ].each do |verbo, ruta, params|
      pedir(verbo, ruta, params)
      assert_response :forbidden, "supervisor: #{verbo} #{ruta}"
    end
    con_tenant(@empresa) do
      assert_equal [ "gasto", "gasto", "reposicion" ], MovimientoCajaChica.order(:id).pluck(:tipo)
      assert_equal 1, CajaChica.count
    end
  end

  test "el supervisor de Centro no ve la caja chica de Norte ni repone desde un turno de Norte" do
    norte = caja_chica!(tiendas(:norte), fondo: 70_000)
    gasto_norte = movimiento_chica!(norte, :gasto, 1_000, descripcion: "Gasto secreto de Norte")
    iniciar_sesion(usuarios(:supervisor))

    get cajas_chicas_path
    assert_select "#caja_chica_#{@centro.id}"
    assert_select "#caja_chica_#{norte.id}", count: 0
    assert_no_match(/Tienda Norte/, response.body)

    rutas_de(norte, gasto_norte).each do |verbo, ruta, params|
      pedir(verbo, ruta, params)
      assert_response :forbidden, "supervisor: #{verbo} #{ruta}"
    end

    turno_norte = con_tenant(@empresa) { SesionCaja.abrir!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 100_000) }
    post movimientos_caja_chica_path(@centro),
         params: { operacion: { tipo: "reposicion", origen: "caja", sesion_caja_id: turno_norte.id, monto: "5" } }
    assert_response :forbidden
    con_tenant(@empresa) do
      assert_empty MovimientoCaja.all.to_a
      assert_equal 2, MovimientoCajaChica.count
    end
  end

  test "el admin hace todo: crear, cambiar el fondo, ajustar y ver el comprobante" do
    iniciar_sesion(usuarios(:admin))
    get caja_chica_path(@centro)
    %w[#accion-gasto #accion-reposicion #accion-ajuste #accion-editar].each { |selector| assert_select selector }
    rutas_de(@centro, @gasto).each do |verbo, ruta, params|
      pedir(verbo, ruta, params)
      assert_includes [ 200, 302 ], response.status, "admin: #{verbo} #{ruta} (#{response.status})"
    end
    post cajas_chicas_path, params: { caja_chica: { tienda_id: tiendas(:norte).id, fondo: "100" } }
    assert_response :redirect
    con_tenant(@empresa) { assert_equal 2, CajaChica.count }
  end

  test "caja chica, tienda, turno y movimiento de otra empresa no se encuentran" do
    ajena = caja_chica!(tiendas(:segunda), fondo: 50_000)
    gasto_ajeno = movimiento_chica!(ajena, :gasto, 1_000, descripcion: "Gasto de la ferretería", usuario: usuarios(:cajero_segunda))
    iniciar_sesion(usuarios(:admin))

    get cajas_chicas_path
    assert_respuesta_aislada(tiendas(:segunda).nombre)
    get caja_chica_path(@centro)
    assert_respuesta_aislada(tiendas(:segunda).nombre, gasto_ajeno.descripcion)
    get new_caja_chica_path
    assert_respuesta_aislada(tiendas(:segunda).nombre)

    rutas_de(ajena, gasto_ajeno).each do |verbo, ruta, params|
      pedir(verbo, ruta, params)
      assert_response :not_found, "admin: #{verbo} #{ruta}"
    end

    # Un movimiento de otra empresa pedido por la caja chica propia.
    get comprobante_caja_chica_path(@centro, movimiento_id: gasto_ajeno.id)
    assert_response :not_found

    # Turno de otra empresa como origen de la reposición.
    post movimientos_caja_chica_path(@centro),
         params: { operacion: { tipo: "reposicion", origen: "caja", sesion_caja_id: sesiones_caja(:segunda_abierta).id, monto: "5" } }
    assert_response :not_found

    # Tienda de otra empresa al crear.
    post cajas_chicas_path, params: { caja_chica: { tienda_id: tiendas(:segunda).id, fondo: "100" } }
    assert_response :unprocessable_entity

    sin_tenant do
      assert_equal 50_000, ajena.reload.fondo_centavos
      assert_equal 1, MovimientoCajaChica.where(caja_chica: ajena).count
      assert_empty MovimientoCaja.where(sesion_caja: sesiones_caja(:segunda_abierta)).to_a
      assert_equal 2, CajaChica.count
    end
    assert_aislado(CajaChica, propia: @empresa, ajena: empresas(:secundaria))
    assert_aislado(MovimientoCajaChica, propia: @empresa, ajena: empresas(:secundaria))
  end
end
