require "test_helper"

# Pantallas de caja chica: crear, cambiar el fondo, gastos con comprobante, reposiciones (también desde la caja de
# ventas), ajustes, el reporte del periodo con su Excel y el comprobante servido solo después de autorizar.
class CajaChicaPantallasTest < ActionDispatch::IntegrationTest
  setup do
    @empresa = empresas(:principal)
    @centro = tiendas(:centro)
  end

  def caja_de(tienda) = con_tenant(tienda.empresa) { CajaChica.find_by!(tienda: tienda) }

  test "el admin crea la caja chica de una tienda con su fondo en lempiras y la ve en la lista" do
    iniciar_sesion(usuarios(:admin))
    get cajas_chicas_path
    assert_response :success
    assert_select "a[href='#{new_caja_chica_path}']", minimum: 1

    get new_caja_chica_path
    assert_response :success
    assert_select "select[name='caja_chica[tienda_id]'] option[value!='']", 2 # centro y norte

    post cajas_chicas_path, params: { caja_chica: { tienda_id: @centro.id, fondo: "1,000.00" } }
    caja = caja_de(@centro)
    assert_redirected_to caja_chica_path(caja)
    assert_equal [ 100_000, true ], caja.values_at(:fondo_centavos, :activa)
    follow_redirect!
    assert_select "#kpi-saldo", /L 1,000\.00/

    get new_caja_chica_path
    assert_select "select[name='caja_chica[tienda_id]'] option[value!='']", 1 # ya solo norte

    post cajas_chicas_path, params: { caja_chica: { tienda_id: @centro.id, fondo: "500" } }
    assert_response :unprocessable_entity
    assert_select "#error-caja-chica", /todavía no tenga caja chica/

    post cajas_chicas_path, params: { caja_chica: { tienda_id: tiendas(:norte).id, fondo: "1,5" } }
    assert_response :unprocessable_entity
    assert_select "#error-caja-chica", /no es válido/
    post cajas_chicas_path, params: { caja_chica: { tienda_id: tiendas(:norte).id, fondo: "0" } }
    assert_response :unprocessable_entity
    assert_equal 1, con_tenant(@empresa) { CajaChica.count }

    get cajas_chicas_path
    assert_select "#caja_chica_#{caja.id}", /Tienda Centro.*L 1,000\.00/m
  end

  test "el admin cambia el fondo y desactiva la caja chica" do
    caja = caja_chica!(@centro, fondo: 100_000)
    iniciar_sesion(usuarios(:admin))

    get edit_caja_chica_path(caja)
    assert_response :success
    assert_select "input[name='caja_chica[fondo]'][value='1000.00']"

    patch caja_chica_path(caja), params: { caja_chica: { fondo: "1,500.50", activa: "1" } }
    assert_redirected_to caja_chica_path(caja)
    assert_equal 150_050, caja.reload.fondo_centavos

    patch caja_chica_path(caja), params: { caja_chica: { fondo: "abc", activa: "1" } }
    assert_response :unprocessable_entity
    assert_equal 150_050, caja.reload.fondo_centavos

    patch caja_chica_path(caja), params: { caja_chica: { fondo: "1,500.50", activa: "0" } }
    refute caja.reload.activa?
    get caja_chica_path(caja)
    assert_select "#accion-gasto", count: 0
    get nuevo_movimiento_caja_chica_path(caja, tipo: "gasto")
    assert_response :forbidden
  end

  test "el supervisor registra un gasto con comprobante, lo ve en la lista y descarga el comprobante" do
    caja = caja_chica!(@centro, fondo: 100_000)
    iniciar_sesion(usuarios(:supervisor))

    get nuevo_movimiento_caja_chica_path(caja, tipo: "gasto")
    assert_response :success
    assert_select "select[name='operacion[categoria]'] option[value='alimentacion']", "Alimentación"
    assert_select "input[type=file][name='operacion[comprobante]']"

    post movimientos_caja_chica_path(caja), params: { operacion: {
      tipo: "gasto", monto: "185.50", categoria: "combustible", descripcion: "Gasolina de la moto",
      comprobante: archivo_comprobante("factura.png", "image/png")
    } }
    assert_redirected_to caja_chica_path(caja)
    assert_equal "Gasto de L 185.50 registrado.", flash[:notice]
    movimiento = con_tenant(@empresa) { MovimientoCajaChica.last }
    assert_equal [ usuarios(:supervisor).id, 18_550 ], movimiento.values_at(:usuario_id, :monto_centavos)

    follow_redirect!
    assert_select "#kpi-saldo", /L 814\.50/
    assert_select "#movimientos-caja-chica tbody tr", 1
    assert_select "#movimientos-caja-chica", /Combustible.*Gasolina de la moto/m
    assert_select "#tabla-categorias", /Combustible.*L 185\.50/m

    get comprobante_caja_chica_path(caja, movimiento_id: movimiento.id)
    assert_response :success
    assert_equal "image/png", response.media_type
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal File.binread(Rails.root.join("test/fixtures/files/compras/factura.png")), response.body
  end

  test "un gasto mayor que el saldo vuelve al formulario con el motivo" do
    caja = caja_chica!(@centro, fondo: 10_000)
    iniciar_sesion(usuarios(:admin))

    post movimientos_caja_chica_path(caja), params: { operacion: { tipo: "gasto", monto: "150", categoria: "limpieza", descripcion: "Trapeador" } }
    assert_response :unprocessable_entity
    assert_select "#errores-movimiento", /El gasto de L 150\.00 es mayor que el saldo de la caja chica \(L 100\.00\)/
    assert_select "input[name='operacion[monto]'][value='150']"
    assert_equal 0, con_tenant(@empresa) { MovimientoCajaChica.count }
  end

  test "reposición desde un turno abierto de la tienda: salida en el turno y reposición en la caja chica" do
    caja = caja_chica!(@centro, fondo: 100_000)
    movimiento_chica!(caja, :gasto, 40_000)
    sesion = sesiones_caja(:abierta)
    iniciar_sesion(usuarios(:supervisor))

    get nuevo_movimiento_caja_chica_path(caja, tipo: "reposicion")
    assert_response :success
    assert_select "input[name='operacion[monto]'][value='400.00']" # lo que falta para volver al fondo
    # Un solo select: "De afuera" (vacío, por omisión) o un turno abierto de la tienda.
    assert_select "select[name='operacion[sesion_caja_id]'] option[value='']", "De afuera (gerencia, banco)"
    assert_select "select[name='operacion[sesion_caja_id]'] option[selected]", count: 0
    assert_select "select[name='operacion[sesion_caja_id]'] option[value='#{sesion.id}']", /De la caja de ventas: Caja 1/

    # Como lo manda el formulario: solo el turno, sin origen.
    post movimientos_caja_chica_path(caja), params: { operacion: { tipo: "reposicion", sesion_caja_id: sesion.id, monto: "400" } }
    assert_redirected_to caja_chica_path(caja)
    assert_match(/salió del turno de Caja 1/, flash[:notice])
    con_tenant(@empresa) do
      salida = MovimientoCaja.find_by!(sesion_caja: sesion)
      assert_equal [ "salida", 40_000, "Reposición caja chica" ], salida.values_at(:tipo, :monto_centavos, :motivo)
      assert_equal salida.id, MovimientoCajaChica.tipo_reposicion.last.movimiento_caja_id
      assert_equal 100_000, caja.saldo_centavos
      assert_equal 10_000, CierreSesion.find(sesion.id).efectivo_esperado_calculado_centavos
    end

    get caja_chica_path(caja)
    assert_select "#reposiciones-desde-caja", "L 400.00"
    assert_select "#movimientos-caja-chica", /Salió del turno de Caja 1/

    # El turno ya cerrado no se ofrece y no se acepta.
    con_tenant(@empresa) { SesionCaja.find(sesion.id).cerrar!(efectivo_contado_centavos: 10_000) }
    get nuevo_movimiento_caja_chica_path(caja, tipo: "reposicion")
    assert_select "#sin-turnos"
    post movimientos_caja_chica_path(caja), params: { operacion: { tipo: "reposicion", origen: "caja", sesion_caja_id: sesion.id, monto: "10" } }
    assert_response :unprocessable_entity
    assert_select "#errores-movimiento", /El turno de caja ya está cerrado/
  end

  test "el admin no repone desde un turno de otra tienda; una reposición externa no toca la caja de ventas" do
    caja = caja_chica!(@centro, fondo: 100_000)
    norte = con_tenant(@empresa) { SesionCaja.abrir!(caja: cajas(:caja_norte), usuario: usuarios(:admin), fondo_inicial_centavos: 100_000) }
    iniciar_sesion(usuarios(:admin))

    get nuevo_movimiento_caja_chica_path(caja, tipo: "reposicion")
    assert_select "select[name='operacion[sesion_caja_id]'] option[value='#{norte.id}']", count: 0

    post movimientos_caja_chica_path(caja), params: { operacion: { tipo: "reposicion", origen: "caja", sesion_caja_id: norte.id, monto: "10" } }
    assert_response :unprocessable_entity
    assert_select "#errores-movimiento", /es de otra tienda/

    post movimientos_caja_chica_path(caja), params: { operacion: { tipo: "reposicion", origen: "externo", monto: "25", descripcion: "" } }
    assert_redirected_to caja_chica_path(caja)
    con_tenant(@empresa) do
      assert_empty MovimientoCaja.all.to_a
      assert_equal [ 2_500, nil, "Reposición" ], MovimientoCajaChica.last.values_at(:monto_centavos, :movimiento_caja_id, :descripcion)
    end
  end

  test "el admin registra un ajuste con signo y descripción" do
    caja = caja_chica!(@centro, fondo: 100_000)
    iniciar_sesion(usuarios(:admin))

    get nuevo_movimiento_caja_chica_path(caja, tipo: "ajuste")
    assert_select "input[type=radio][name='operacion[signo]']", 2
    post movimientos_caja_chica_path(caja), params: { operacion: { tipo: "ajuste", signo: "resta", monto: "20", descripcion: "Conteo del viernes" } }
    assert_redirected_to caja_chica_path(caja)
    assert_equal "Ajuste de -L 20.00 registrado.", flash[:notice]
    assert_equal 98_000, con_tenant(@empresa) { caja.saldo_centavos }

    post movimientos_caja_chica_path(caja), params: { operacion: { tipo: "ajuste", signo: "suma", monto: "20", descripcion: "" } }
    assert_response :unprocessable_entity
    assert_select "#errores-movimiento", /Descripción no puede estar en blanco/
  end

  test "reporte del periodo con filtro por tipo y exportación a Excel" do
    caja = caja_chica!(@centro, fondo: 100_000)
    hoy = Reportes::Periodo.dia
    movimiento_chica!(caja, :gasto, 10_000, categoria: "limpieza", descripcion: "Mes pasado", creado_at: Reportes::Periodo.mes.begin - 1.day)
    movimiento_chica!(caja, :gasto, 2_500, categoria: "mensajeria", descripcion: "Envío", creado_at: hoy.begin + 1.hour)
    movimiento_chica!(caja, :reposicion, 5_000, descripcion: "Gerencia", creado_at: hoy.begin + 2.hours)
    iniciar_sesion(usuarios(:admin))

    get caja_chica_path(caja, periodo: "dia", fecha: Reportes::Periodo.hoy.iso8601)
    assert_response :success
    assert_select "#saldo-inicial", "L 900.00"
    assert_select "#total-gastos", "-L 25.00"
    assert_select "#total-reposiciones", "L 50.00"
    assert_select "#saldo-final", "L 925.00"
    assert_select "#movimientos-caja-chica tbody tr", 2

    get caja_chica_path(caja, periodo: "dia", fecha: Reportes::Periodo.hoy.iso8601, tipo: "gasto")
    assert_select "#movimientos-caja-chica tbody tr", 1
    assert_select "#movimientos-caja-chica", /Envío/

    get caja_chica_path(caja, format: :xlsx, periodo: "dia", fecha: Reportes::Periodo.hoy.iso8601)
    assert_response :success
    assert_equal "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", response.media_type
    assert_match(/caja-chica-000-dia-/, response.headers["Content-Disposition"])
    assert response.body.start_with?("PK")

    get new_caja_chica_path(format: :xlsx)
    assert_response :not_acceptable
    get cajas_chicas_path(format: :json)
    assert_response :not_acceptable
  end
end
